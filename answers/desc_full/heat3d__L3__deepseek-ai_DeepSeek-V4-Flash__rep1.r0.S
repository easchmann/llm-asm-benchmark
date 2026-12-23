    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdi, %r12       # tsteps
    movq    %rsi, %r13       # n
    movq    %rdx, %r14       # A
    movq    %rcx, %r15       # B

    # Strides in elements
    movq    %r13, %rax
    imulq   %rax, %rax       # n^2
    movq    %rax, %rbx       # stride_i (in elements)
    # stride_j = n, stride_k = 1

    # Interior bound = n-2
    movq    %r13, %r8
    subq    $2, %r8

    xorq    %r9, %r9         # step
step_loop:
    cmpq    %r12, %r9
    jge     done

    # Pass 1: A -> B
    movq    $1, %r10         # i
i_loop:
    cmpq    %r8, %r10
    jg      i_done
    movq    $1, %r11         # j
j_loop:
    cmpq    %r8, %r11
    jg      i_next
    movq    $1, %rcx         # k
k_loop:
    cmpq    %r8, %rcx
    jg      j_next

    # Compute offset = (i*n + j)*n + k
    movq    %r10, %rax
    imulq   %r13, %rax       # i*n
    addq    %r11, %rax       # +j
    imulq   %r13, %rax       # *n
    addq    %rcx, %rax       # +k

    # Get pointers
    leaq    (%r14,%rax,8), %rsi  # A pointer
    leaq    (%r15,%rax,8), %rdi  # B pointer

    # Compute second diff for k (stride 1)
    movsd   -8(%rsi), %xmm0      # A[k-1]
    movsd   8(%rsi), %xmm1       # A[k+1]
    addsd   %xmm1, %xmm0
    movsd   (%rsi), %xmm2
    addsd   %xmm2, %xmm2
    subsd   %xmm2, %xmm0         # diff_k

    # j direction: A[offset-n] and A[offset+n]
    movq    %r13, %rdx
    negq    %rdx
    movsd   (%rsi,%rdx,8), %xmm1 # A[offset-n]
    movq    %r13, %rdx
    movsd   (%rsi,%rdx,8), %xmm3 # A[offset+n]
    addsd   %xmm3, %xmm1
    addsd   %xmm2, %xmm1         # add 2*A again? No, we need -2*A.
    subsd   %xmm2, %xmm1         # Wait, we already have 2*A in xmm2.

    # Better: accumulate in xmm0
    # diff_j = A[offset-n] - 2A + A[offset+n]
    movsd   (%rsi,%rdx,8), %xmm1
    movsd   -%r13*8(%rsi), %xmm3  # Actually use arithmetic
    # Let's do this:
    movq    %r13, %rdx
    imulq   $8, %rdx, %rdx
    movsd   (%rsi,%rdx,8), %xmm1   # A[offset+n]
    movsd   -(%rsi,%rdx,8), %xmm3  # A[offset-n]  (AT&T syntax)
    addsd   %xmm3, %xmm1
    subsd   %xmm2, %xmm1           # -2A

    addq    %xmm1, %xmm0           # add to total diff

    # i direction: A[offset-n^2] and A[offset+n^2]
    movq    %rbx, %rdx
    imulq   $8, %rdx, %rdx
    movsd   (%rsi,%rdx,8), %xmm1   # A[offset+n^2]
    movsd   -(%rsi,%rdx,8), %xmm3  # A[offset-n^2]
    addsd   %xmm3, %xmm1
    subsd   %xmm2, %xmm1           # -2A

    addq    %xmm1, %xmm0           # total diff

    # B = A + 0.125 * diff
    movsd   (%rsi), %xmm3          # A
    mulsd   $0.125, %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%rdi)          # B[offset]

    incq    %rcx
    jmp     k_loop
j_next:
    incq    %r11
    jmp     j_loop
i_next:
    incq    %r10
    jmp     i_loop
i_done:

    # Pass 2: B -> A (swap pointers)
    movq    %r14, %rsi
    movq    %r15, %r14
    movq    %rsi, %r15

    # But we need to restore original A and B for next iteration? No, we swap.

    incq    %r9
    jmp     step_loop

done:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size heat3d, .-heat3d
