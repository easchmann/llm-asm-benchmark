    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V calling convention:
    # rdi: n
    # xmm0: alpha
    # xmm1: beta
    # rsi: A
    # rdx: B
    # rcx: tmp
    # r8:  x
    # r9:  y

    pushq   %rbp
    movq    %rsp, %rbp

    # Save callee-saved registers we plan to use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Save arguments to callee-saved or temp registers
    movq    %rdi, %r15              # r15 = n
    movq    %rsi, %r10              # r10 = A base
    movq    %rdx, %r11              # r11 = B base
    movq    %r8,  %r12              # r12 = x base
    movq    %r9,  %r13              # r13 = y base

    # Keep alpha in xmm0, beta in xmm1

    # We'll use:
    # r14 as outer loop counter i
    # rbx as inner loop counter (number of 4-element blocks done)
    # rax as scratch
    # rsi, rdx, rcx as pointers in inner loop (A_row, B_row, x_ptr)

    xorl    %r14d, %r14d            # i = 0

.outer_loop:
    cmpq    %r15, %r14
    jge     .done

    # Compute row offset: i * n * 8
    # rax = i * n
    movq    %r14, %rax
    imulq   %r15, %rax              # rax = i * n
    shlq    $3, %rax                # rax = i * n * 8

    # Set up pointers for this row
    leaq    0(%r10, %rax), %rsi     # rsi = A + i*n*8 (A row pointer)
    leaq    0(%r11, %rax), %rdx     # rdx = B + i*n*8 (B row pointer)
    movq    %r12, %r11              # r11 = x pointer (reuse r11 since B base is in r11? No, r11 is B base)
    # Wait, r11 is B base. We need x pointer.
    # Let's use rcx for x pointer.
    movq    %r12, %rcx              # rcx = x pointer
    leaq    0(%r13, %r14, 8), %r11  # r11 = y + i*8 (y pointer for this row)

    # Initialize accumulators to 0
    vxorpd  %ymm2, %ymm2, %ymm2     # tmp_acc (4 doubles)
    vxorpd  %ymm3, %ymm3, %ymm3     # y_acc (4 doubles)

    # Compute number of 4-element blocks
    movq    %r15, %rax
    shrq    $2, %rax                 # rax = n / 4
    xorl    %ebx, %ebx               # rbx = 0 (block counter)

.inner_loop:
    cmpq    %rax, %rbx
    jge     .tail_start

    # Load 4 doubles from x
    movq    %rbx, %r14               # use r14 for scaled index
    # Actually, we need to multiply by 32 (4*8).
    # Let's just use a scaled index.
    # rsi, rdx, rcx are base pointers. We increment them by 32 each time.
    
    vmovupd 0(%rcx), %ymm4           # x[0..3]
    vmovupd 0(%rsi), %ymm5           # A[0..3]
    vmovupd 0(%rdx), %ymm6           # B[0..3]

    # tmp_acc += A * x
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # y_acc += B * x
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    # Advance pointers
    addq    $32, %rcx                # x += 32
    addq    $32, %rsi                # A += 32
    addq    $32, %rdx                # B += 32

    incq    %rbx
    jmp     .inner_loop

.tail_start:
    # Handle tail: 0 to 3 remaining elements
    # rsi, rdx, rcx point to the start of the tail
    # rbx = number of full blocks, so tail index = rbx * 4
    # But we can just use rsi, rdx, rcx directly since they were incremented.
    
    # Number of tail elements = n % 4
    movq    %r15, %rax
    andq    $3, %rax                 # rax = n % 4 (0,1,2,3)
    xorl    %r14d, %r14d             # r14 = tail counter k

.tail_loop:
    cmpq    %rax, %r14
    jge     .reduce

    # k = r14
    # We need to add to lane k of ymm2 and ymm3
    # Since k is 0, 1, 2, or 3, and we only have at most 3 iterations,
    # we can use a simple approach:
    # Store ymm2 and ymm3 to stack, do scalar add, load back.
    # But that's 3 iterations max, so let's just do it simply.
    
    # Load scalar values
    movsd   0(%rcx), %xmm4           # x_val
    movsd   0(%rsi), %xmm5           # A_val
    movsd   0(%rdx), %xmm6           # B_val

    # Compute products
    mulsd   %xmm4, %xmm5             # xmm5 = A_val * x_val
    mulsd   %xmm4, %xmm6             # xmm6 = B_val * x_val

    # Add to correct lane of ymm2 and ymm3
    # We'll store ymm2 and ymm3 to stack, modify, reload.
    # Stack space: we'll use 32 bytes for ymm2 and 32 for ymm3
    # Current rsp is aligned after pushes. Let's use -48(%rsp) and -80(%rsp) to be safe.
    
    vmovupd %ymm2, -48(%rsp)
    vmovupd %ymm3, -80(%rsp)

    # Compute offset within the 32-byte block: k * 8
    movq    %r14, %rax
    shlq    $3, %rax                 # rax = k * 8

    # Add to tmp acc (ymm2 stack copy)
    leaq    -48(%rsp, %rax), %rbx    # rbx = &stack_tmp[k]
    addsd   (%rbx), %xmm5            # xmm5 += stack_tmp[k]  (wait, addsd dest,src -> xmm5 = xmm5 + mem)
    # Actually: addsd %xmm5, (%rbx) would be mem += xmm5? No.
    # addsd src, dest: dest = dest + src
    # So: addsd %xmm5, (%rbx) means (%rbx) = (%rbx) + xmm5
    # But we want to do it in a temp, then store.
    # Let's do:
    # movsd (%rbx), %xmm7
    # addsd %xmm5, %xmm7
    # movsd %xmm7, (%rbx)
    
    movsd   (%rbx), %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, (%rbx)

    # Add to y acc (ymm3 stack copy)
    leaq    -80(%rsp, %rax), %rbx    # rbx = &stack_y[k]
    movsd   (%rbx), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%rbx)

    # Reload accumulators
    vmovupd -48(%rsp), %ymm2
    vmovupd -80(%rsp), %ymm3

    # Advance pointers
    addq    $8, %rcx
    addq    $8, %rsi
    addq    $8, %rdx

    incq    %r14
    jmp     .tail_loop

.reduce:
    # Reduce ymm2 to scalar tmp_sum
    # ymm2 = [t0, t1, t2, t3]
    # Sum = t0+t1+t2+t3
    
    # Add low and high 128-bit halves
    vextractf128 $1, %ymm2, %ymm4    # ymm4 = [t2, t3]
    vaddpd      %xmm4, %xmm2, %xmm2  # xmm2 = [t0+t2, t1+t3]
    
    # Horizontal add
    # xmm2 = [a, b] where a=t0+t2, b=t1+t3
    # We want a+b
    vshufpd     $0x1, %xmm2, %xmm2, %xmm2  # xmm2 = [b, a]
    vaddpd      %xmm2, %xmm2, %xmm2        # xmm2 = [a+b, a+b]
    # tmp_sum is in xmm2 (low double)

    # Reduce ymm3 to scalar y_sum
    vextractf128 $1, %ymm3, %ymm4    # ymm4 = [y2, y3]
    vaddpd      %xmm4, %xmm3, %xmm3  # xmm3 = [y0+y2, y1+y3]
    vshufpd     $0x1, %xmm3, %xmm3, %xmm3  # xmm3 = [y1+y3, y0+y2]
    vaddpd      %xmm3, %xmm3, %xmm3        # xmm3 = [y_sum, y_sum]
    # y_sum is in xmm3 (low double)

    # y[i] = alpha * tmp_sum + beta * y_sum
    # alpha in xmm0, beta in xmm1
    mulsd       %xmm2, %xmm0         # xmm0 = alpha * tmp_sum (wait, mulsd src,dest -> dest = dest*src)
    # So: mulsd %xmm0, %xmm2 -> xmm2 = xmm2 * xmm0 = tmp_sum * alpha
    # Let's do it carefully.
    # mulsd src, dest: dest = dest * src
    # We want tmp_sum * alpha: mulsd %xmm0, %xmm2
    # And y_sum * beta: mulsd %xmm1, %xmm3
    
    mulsd       %xmm0, %xmm2         # xmm2 = tmp_sum * alpha
    mulsd       %xmm1, %xmm3         # xmm3 = y_sum * beta
    addsd       %xmm2, %xmm3         # xmm3 = y_sum*beta + tmp_sum*alpha

    # Store to y[i]
    # r11 = y + i*8
    movsd       %xmm3, 0(%r11)

    incq        %r14
    jmp         .outer_loop

.done:
    # Restore registers
    vzeroupper

    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
