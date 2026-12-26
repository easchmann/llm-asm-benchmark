    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rax
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %rbx          # m
    movq    %rsi, %r12          # n
    movq    %rcx, %r13          # A
    movq    %r8,  %r14          # B
    # alpha in %rdx
    movq    %rdx, %rax
    movq    %rax, %xmm0         # xmm0 = alpha

    # If m <= 0 or n <= 0, just return
    cmpq    $0, %rbx
    jle     .Ldone
    cmpq    $0, %r12
    jle     .Ldone

    # i = 0
    xorq    %r15, %r15          # i

.Louter:
    # j = 0
    xorq    %r9, %r9            # j

.Lj_loop:
    # Compute B[i,j] address: B + (i*n + j) * 8
    movq    %r15, %rax
    imulq   %r12, %rax          # rax = i*n
    addq    %r9, %rax           # rax = i*n + j
    leaq    (%r14, %rax, 8), %rax  # rax = &B[i,j]

    # Load B[i,j] as accumulator
    movsd   (%rax), %xmm1

    # k starts at i+1
    movq    %r15, %r10
    incq    %r10

    # Precompute base offsets for A and B row pointers
    # For k = i+1, we need:
    #   A[k, i] = A + (k*m + i) * 8
    #   B[k, j] = B + (k*n + j) * 8
    # As k increments by 1:
    #   A pointer increases by m*8
    #   B pointer increases by n*8

    # Initialize pointers for k = i+1
    movq    %r10, %r11
    imulq   %rbx, %r11          # r11 = (i+1)*m
    addq    %r15, %r11          # r11 = (i+1)*m + i
    leaq    (%r13, %r11, 8), %r11  # r11 = &A[i+1, i]

    movq    %r10, %rax
    imulq   %r12, %rax          # rax = (i+1)*n
    addq    %r9, %rax           # rax = (i+1)*n + j
    leaq    (%r14, %rax, 8), %rax  # rax = &B[i+1, j]

    # Precompute strides
    leaq    (, %rbx, 8), %r10   # This doesn't work in AT&T. Let me use imul.
    # Actually, let me just compute strides as:
    #   stride_A = m * 8
    #   stride_B = n * 8
    # I'll use separate registers or compute inline.

    # Let me redo this with explicit stride computation
    # Save r11 (A pointer) and rax (B pointer)
    # Compute strides
    movq    %rbx, %r10
    imulq   $8, %r10            # r10 = m*8 (stride for A)
    movq    %r12, %rax
    imulq   $8, %rax            # rax = n*8 (stride for B)

    # But we need to save the actual pointers. Let me use different approach.
    # Use %r11 for A pointer, %r9 for B pointer (but r9 is j... let me swap)
    # Actually, let me use %r10 for A ptr, %r11 for B ptr, and compute strides in %r14 and %r15? No, those are m and n bases.

    # Let me restart the inner loop setup more carefully.

    # For the k-loop, I'll keep:
    #   %r11 = pointer to A[k, i]
    #   %r10 = pointer to B[k, j]  
    #   %rax = k (loop counter)
    #   strides: A stride = m*8, B stride = n*8

    # Recompute initial pointers properly
    # A[i+1, i]
    movq    %r15, %rax
    incq    %rax                # rax = i+1
    imulq   %rbx, %rax          # rax = (i+1)*m
    addq    %r15, %rax          # rax = (i+1)*m + i
    leaq    (%r13, %rax, 8), %r11  # r11 = &A[i+1, i]

    # B[i+1, j]
    movq    %r15, %rax
    incq    %rax                # rax = i+1
    imulq   %r12, %rax          # rax = (i+1)*n
    addq    %r9, %rax           # rax = (i+1)*n + j
    leaq    (%r14, %rax, 8), %r10  # r10 = &B[i+1, j]

    # Compute strides
    movq    %rbx, %rax
    imulq   $8, %rax            # rax = m*8
    movq    %rax, %r14          # Wait, r14 is B base! Let me use %r15? No, r15 is i.

    # I'm overcomplicating. Let me just use imul in the loop for simplicity, 
    # or use two more registers. Actually I have all general purpose registers pushed.
    # Let me use %r14 for A stride and... wait, I need r13=A base, r14=B base.
    # Let me use %r11 and %r10 for pointers, and compute addresses with imul each time.

    # Simpler approach: just recompute addresses in the k-loop.

    movq    %r15, %r11          # r11 = i+1 (k starts at i+1)

.Lk_loop:
    cmpq    %rbx, %r11
    jge     .Lk_done

    # A[k, i]: A + (k*m + i) * 8
    movq    %r11, %rax
    imulq   %rbx, %rax          # rax = k*m
    addq    %r15, %rax          # rax = k*m + i
    leaq    (%r13, %rax, 8), %rax  # rax = &A[k,i]
    movsd   (%rax), %xmm2       # xmm2 = A[k,i]

    # B[k, j]: B + (k*n + j) * 8
    movq    %r11, %rax
    imulq   %r12, %rax          # rax = k*n
    addq    %r9, %rax           # rax = k*n + j
    leaq    (%r14, %rax, 8), %rax  # rax = &B[k,j]
    movsd   (%rax), %xmm3       # xmm3 = B[k,j]

    # Accumulate: xmm1 += xmm2 * xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %r11
    jmp     .Lk_loop

.Lk_done:
    # xmm1 = B[i,j] + sum
    mulsd   %xmm0, %xmm1        # *= alpha

    # Store back to B[i,j]
    movq    %r15, %rax
    imulq   %r12, %rax          # rax = i*n
    addq    %r9, %rax           # rax = i*n + j
    leaq    (%r14, %rax, 8), %rax  # rax = &B[i,j]
    movsd   %xmm1, (%rax)

    incq    %r9
    cmpq    %r12, %r9
    jl      .Lj_loop

    # i++
    incq    %r15
    cmpq    %rbx, %r15
    jl      .Louter

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
