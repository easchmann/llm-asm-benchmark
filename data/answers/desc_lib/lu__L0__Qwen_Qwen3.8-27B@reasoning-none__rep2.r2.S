    .text
    .globl lu
    .type lu, @function
    .align 32

lu:
    pushq %rbp
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbx
    pushq %rax

    # Save arguments to callee-saved registers
    movq %rdi, %r15      # r15 = n
    movq %rsi, %r14      # r14 = A
    movq %rdx, %r13      # r13 = ipiv
    movq $0, %rax        # rax = info

    # Load fabs mask (0x7FFFFFFF7FFFFFFF) into memory for use with andpd
    movabsq $0x7FFFFFFF7FFFFFFF, %rcx
    movq %rcx, -8(%rsp)
    movq %rcx, -16(%rsp)
    # Create mask in an xmm register: xmm15 = 0x7FFFFFFF7FFFFFFF7FFFFFFF7FFFFFFF
    movdqa -8(%rsp), %xmm15

    # k = 0
    movq $0, %r11

.Louter_k:
    cmpq %r11, %r15
    jge .Ldone

    # p = k
    movq %r11, %r9

    # best = fabs(A[p*n + k])
    movq %r9, %r8
    imulq %r15, %r8
    addq %r11, %r8
    movsd (%r14, %r8, 1), %xmm0
    movapd %xmm0, %xmm1
    andpd %xmm15, %xmm1
    movapd %xmm1, %xmm2    # xmm2 = best = fabs(A[p*n + k])

    # Search loop: i = k+1 to n-1
    leaq 1(%r11), %r10
.Lsearch_i:
    cmpq %r10, %r15
    jge .Lsearch_done

    # val = A[i*n + k]
    movq %r10, %r8
    imulq %r15, %r8
    addq %r11, %r8
    movsd (%r14, %r8, 1), %xmm3
    movapd %xmm3, %xmm4
    andpd %xmm15, %xmm4
    # Compare: if fabs(val) > best
    ucomisd %xmm2, %xmm4
    ja .Lupdate_p
    jmp .Lnext_i

.Lupdate_p:
    movq %r10, %r9         # p = i
    movapd %xmm4, %xmm2    # best = fabs(val)

.Lnext_i:
    addq $1, %r10
    jmp .Lsearch_i

.Lsearch_done:
    # ipiv[k] = p
    movq %r9, (%r13, %r11, 1)

    # Check if A[p*n + k] == 0.0
    movq %r9, %r8
    imulq %r15, %r8
    addq %r11, %r8
    movsd (%r14, %r8, 1), %xmm0
    # Compare with zero: ucomisd 0.0, xmm0
    # If equal, it's zero
    movsd (%r14, %r8, 1), %xmm5  # reload
    xorpd %xmm5, %xmm5           # zero
    ucomisd %xmm5, %xmm0
    jbe .Lzero_pivot             # if <= 0 (i.e., equal to 0), treat as zero
    
    # Non-zero pivot
    # If p != k, swap rows k and p
    cmpq %r9, %r11
    je .Lno_swap

    # Swap row k and row p in A
    # For j = 0 to n-1: swap A[k*n+j] and A[p*n+j]
    movq $0, %r10
.Lswap_row:
    cmpq %r10, %r15
    jge .Lswap_done
    # A[k*n + j]
    movq %r11, %r8
    imulq %r15, %r8
    addq %r10, %r8
    movsd (%r14, %r8, 1), %xmm3
    # A[p*n + j]
    movq %r9, %r8
    imulq %r15, %r8
    addq %r10, %r8
    movsd (%r14, %r8, 1), %xmm4
    # Store swap
    movq %r11, %r8
    imulq %r15, %r8
    addq %r10, %r8
    movsd %xmm4, (%r14, %r8, 1)
    movq %r9, %r8
    imulq %r15, %r8
    addq %r10, %r8
    movsd %xmm3, (%r14, %r8, 1)
    addq $1, %r10
    jmp .Lswap_row
.Lswap_done:

.Lno_swap:
    # Normalize: for i = k+1 to n-1: A[i*n+k] /= A[k*n+k]
    # Get A[k*n+k]
    movq %r11, %r8
    imulq %r15, %r8
    addq %r11, %r8
    movsd (%r14, %r8, 1), %xmm3

    leaq 1(%r11), %r10
.Lnormalize:
    cmpq %r10, %r15
    jge .Lnormalize_done
    movq %r10, %r8
    imulq %r15, %r8
    addq %r11, %r8
    movsd (%r14, %r8, 1), %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, (%r14, %r8, 1)
    addq $1, %r10
    jmp .Lnormalize
.Lnormalize_done:
    jmp .Lupdate_sub

.Lzero_pivot:
    # A[p*n+k] == 0
    testq %rax, %rax
    jne .Lupdate_sub
    leaq 1(%r11), %rax    # info = k + 1

.Lupdate_sub:
    # Update submatrix: for i = k+1 to n-1, for j = k+1 to n-1:
    # A[i*n+j] -= A[i*n+k] * A[k*n+j]
    leaq 1(%r11), %r10
.Lsub_outer:
    cmpq %r10, %r15
    jge .Lnext_k
    # Load A[i*n+k]
    movq %r10, %r8
    imulq %r15, %r8
    addq %r11, %r8
    movsd (%r14, %r8, 1), %xmm3
    leaq 1(%r11), %rbx
.Lsub_inner:
    cmpq %rbx, %r15
    jge .Lsub_next_i
    # A[i*n + rbx] -= A[i*n+r11] * A[r11*n + rbx]
    # We have A[i*n+r11] in xmm3
    movq %r11, %r8
    imulq %r15, %r8
    addq %rbx, %r8
    movsd (%r14, %r8, 1), %xmm4
    mulsd %xmm3, %xmm4
    movq %r10, %r8
    imulq %r15, %r8
    addq %rbx, %r8
    movsd (%r14, %r8, 1), %xmm5
    subsd %xmm4, %xmm5
    movsd %xmm5, (%r14, %r8, 1)
    addq $1, %rbx
    jmp .Lsub_inner
.Lsub_next_i:
    addq $1, %r10
    jmp .Lsub_outer

.Lnext_k:
    addq $1, %r11
    jmp .Louter_k

.Ldone:
    # rax = info
    popq %rax
    popq %rbx
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

    .size lu, .-lu

    .section .note.GNU-stack,"",@progbits
