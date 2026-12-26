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

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Allocate stack space for tail accumulator storage
    # ymm2 storage at -32(%rsp), ymm3 storage at -64(%rsp)
    # (rsp is now 5*8 = 40 bytes below original, plus 64 for storage = 104 total)
    
    # Save arguments
    movq    %rdi, %r15              # r15 = n
    movq    %rsi, %r12              # r12 = A base
    movq    %rdx, %r13              # r13 = B base
    movq    %r8,  %r14              # r14 = x base
    movq    %r9,  %r11              # r11 = y base

    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha (all lanes)
    vbroadcastsd %xmm1, %ymm1       # ymm1 = beta (all lanes)

    # Outer loop counter
    xorl    %r10d, %r10d            # i = 0

    # Precompute n/4 and n%4
    movq    %r15, %rax
    shrq    $2, %rax                 # rax = n / 4
    movq    %r15, %r13
    andq    $3, %r13                 # r13 = n % 4 (temporarily, B base saved in r13? No, r13 was B base)
    
    # Wait, I overwrote r13 (B base). Let's use r11 for y base? No, r11 is y base.
    # Let's re-plan registers:
    # r15: n
    # r12: A base
    # r13: B base
    # r14: x base
    # r11: y base
    # r10: outer loop i
    # rax: inner loop counter j
    # rbx: tail counter k
    # rsi: A row ptr (working)
    # rdx: B row ptr (working)
    # rcx: x row ptr (working)
    # r8:  y row ptr (working)
    # r9:  n%4 (tail count)
    # r10: i
    # rax: j
    # rbx: k
    # r11: y base
    # r12: A base
    # r13: B base
    # r14: x base
    # r15: n
    
    # Recompute n%4 and n/4 correctly
    movq    %r15, %r9
    andq    $3, %r9                  # r9 = n % 4
    movq    %r15, %rax
    shrq    $2, %rax                 # rax = n / 4 (save this? We'll reload each time or compute)

.outer_loop:
    cmpq    %r15, %r10
    jge     .done

    # Compute row offset: i * n * 8
    movq    %r10, %rax
    imulq   %r15, %rax               # rax = i * n
    shlq    $3, %rax                 # rax = i * n * 8

    # Set up pointers
    leaq    (%r12, %rax), %rsi       # rsi = A + i*n*8
    leaq    (%r13, %rax), %rdx       # rdx = B + i*n*8
    movq    %r14, %rcx               # rcx = x base
    leaq    (%r11, %r10, 8), %r8     # r8 = y + i*8

    # Initialize accumulators
    vxorpd  %ymm2, %ymm2, %ymm2      # tmp_acc
    vxorpd  %ymm3, %ymm3, %ymm3      # y_acc

    # Inner loop: process 4 elements at a time
    movq    %r15, %rax
    shrq    $2, %rax                  # rax = n/4 (number of vector iterations)
    xorl    %rbx, %rbx                # rbx = j = 0

.inner_loop:
    cmpq    %rax, %rbx
    jge     .tail_start

    # Load 4 doubles
    vmovupd 0(%rcx), %ymm4           # x[j..j+3]
    vmovupd 0(%rsi), %ymm5           # A[i*n + j..j+3]
    vmovupd 0(%rdx), %ymm6           # B[i*n + j..j+3]

    # tmp_acc += A * x
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # y_acc += B * x
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    # Advance pointers
    addq    $32, %rcx
    addq    $32, %rsi
    addq    $32, %rdx

    incq    %rbx
    jmp     .inner_loop

.tail_start:
    # Handle tail: n % 4 elements
    # rsi, rdx, rcx point to tail start
    # r9 = n % 4
    xorl    %rbx, %rbx               # rbx = k = 0

.tail_loop:
    cmpq    %r9, %rbx
    jge     .reduce

    # Load scalar values
    movsd   0(%rcx), %xmm4           # x_val
    movsd   0(%rsi), %xmm5           # A_val
    movsd   0(%rdx), %xmm6           # B_val

    # Compute products
    mulsd   %xmm4, %xmm5             # xmm5 = A_val * x_val
    mulsd   %xmm4, %xmm6             # xmm6 = B_val * x_val

    # Add to correct lane of ymm2 and ymm3
    # Use stack to handle arbitrary lane
    movq    %rbx, %rax
    shlq    $3, %rax                 # rax = k * 8

    # tmp_acc storage at -32(%rsp)
    leaq    -32(%rsp, %rax), %r10    # r10 = &tmp_storage[k]
    movsd   (%r10), %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, (%r10)

    # y_acc storage at -64(%rsp)
    leaq    -64(%rsp, %rax), %r10    # r10 = &y_storage[k]
    movsd   (%r10), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r10)

    # Reload accumulators
    vmovupd -32(%rsp), %ymm2
    vmovupd -64(%rsp), %ymm3

    # Advance pointers
    addq    $8, %rcx
    addq    $8, %rsi
    addq    $8, %rdx

    incq    %rbx
    jmp     .tail_loop

.reduce:
    # Reduce ymm2 to scalar tmp_sum
    vextractf128 $1, %ymm2, %xmm4    # xmm4 = [t2, t3]
    vaddpd      %xmm4, %xmm2, %xmm2  # xmm2 = [t0+t2, t1+t3]
    vshufpd     $0x1, %xmm2, %xmm2, %xmm2  # xmm2 = [t1+t3, t0+t2]
    vaddpd      %xmm2, %xmm2, %xmm2        # xmm2 = [tmp_sum, tmp_sum]

    # Reduce ymm3 to scalar y_sum
    vextractf128 $1, %ymm3, %xmm4    # xmm4 = [y2, y3]
    vaddpd      %xmm4, %xmm3, %xmm3  # xmm3 = [y0+y2, y1+y3]
    vshufpd     $0x1, %xmm3, %xmm3, %xmm3  # xmm3 = [y1+y3, y0+y2]
    vaddpd      %xmm3, %xmm3, %xmm3        # xmm3 = [y_sum, y_sum]

    # y[i] = alpha * tmp_sum + beta * y_sum
    mulsd       %xmm0, %xmm2         # xmm2 = tmp_sum * alpha
    mulsd       %xmm1, %xmm3         # xmm3 = y_sum * beta
    addsd       %xmm2, %xmm3         # xmm3 = result

    # Store to y[i]
    movsd       %xmm3, 0(%r8)

    incq        %r10
    jmp         .outer_loop

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
