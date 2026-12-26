    .section .text
    .globl cholesky
    .type cholesky, @function
    .align 16
cholesky:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # %rdi = n, %rsi = A
    movq    %rdi, %r14          # r14 = n
    movq    %rsi, %r12          # r12 = A

    xorl    %eax, %eax          # k = 0

.Lmain_loop:
    cmpl    %r14d, %eax
    jge     .Ldone

    # k = eax
    # Save k
    movl    %eax, %r15d         # r15 = k

    # Compute k*n
    movq    %r14, %rcx
    imulq   %rcx, %r15          # r15 = k*n (but we need k too... let's use a different approach)
    
    # Let me use r10 for k, r11 for i, and other scratch registers
    # r14 = n, r12 = A
    # We need: k, k*n, i, i*n, j, j*n (not needed), accumulators

    # Let me use:
    # r15 = k
    # r10 = k*n
    # r11 = i (in row loop)
    # rcx, rdx, rbx = scratch
    # xmm0-xmm3 = floating point scratch

    movl    %eax, %r15d         # r15 = k
    movq    %r14, %rcx
    movq    %r15, %rax
    imulq   %rcx, %rax          # rax = k*n
    movq    %rax, %r10          # r10 = k*n

    # &A(k,k) = A + (k*n + k)
    movq    %r10, %rcx
    addq    %r15, %rcx          # rcx = k*n + k
    lea     (%r12,%rcx,8), %rdx # rdx = &A(k,k)

    # Load A(k,k)
    movsd   (%rdx), %xmm0

    # Compute sum_{j=0}^{k-1} L(k,j)^2
    pxor    %xmm1, %xmm1        # xmm1 = 0.0 (sum of squares)

    # If k > 0, loop
    testl   %r15d, %r15d
    jle     .Ldiag_sum_done

    # Sum of squares of A[k*n + 0], ..., A[k*n + k-1]
    # Base = A + k*n = r12 + r10
    lea     (%r12,%r10,8), %rcx # rcx = &A[k*n]

    xorl    %ebx, %ebx          # ebx = j = 0
.Ldiag_sq_loop:
    cmpl    %r15d, %ebx
    jge     .Ldiag_sum_done
    # Load A[k*n + j]
    lea     (%rcx,%rbx,8), %rdx
    movsd   (%rdx), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    incl    %ebx
    jmp     .Ldiag_sq_loop

.Ldiag_sum_done:
    # xmm0 = A(k,k), xmm1 = sum of squares
    subsd   %xmm1, %xmm0

    # Check positivity
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    ja      .Lpos_diag

    # Not PD: return k+1
    addl    $1, %eax
    jmp     .Lret

.Lpos_diag:
    sqrtsd  %xmm0, %xmm0
    # Store to A(k,k)
    # &A(k,k) was in rdx, but rdx got clobbered. Recompute.
    movq    %r10, %rcx
    addq    %r15, %rcx
    lea     (%r12,%rcx,8), %rdx
    movsd   %xmm0, (%rdx)
    movapd  %xmm0, %xmm1        # xmm1 = L(k,k)

    # Now process rows i = k+1 to n-1
    movl    %r15d, %r11d        # r11 = i
    addl    $1, %r11d           # r11 = k+1

.Lrow_loop:
    cmpl    %r14d, %r11d
    jge     .Lnext_k

    # i = r11
    # Compute i*n
    movq    %r14, %rcx
    movq    %r11, %rax
    imulq   %rcx, %rax          # rax = i*n
    # &A[i*n + k]
    addq    %r15, %rax          # rax = i*n + k
    lea     (%r12,%rax,8), %rdx # rdx = &A(i,k)

    # Load A(i,k)
    movsd   (%rdx), %xmm0

    # Compute sum_{j=0}^{k-1} L(i,j) * L(k,j)
    # L(i,j) = A[i*n + j]
    # L(k,j) = A[k*n + j]
    pxor    %xmm2, %xmm2        # xmm2 = 0.0 (accumulator for dot product)

    testl   %r15d, %r15d
    jle     .Ldot_done

    # &A[i*n] and &A[k*n]
    # &A[i*n] = r12 + i*n = r12 + (rax - k)
    movq    %rax, %rcx
    subq    %r15, %rcx          # rcx = i*n
    lea     (%r12,%rcx,8), %rcx # rcx = &A[i*n]  (reusing rcx, clobbered)
    # &A[k*n] = r12 + r10
    lea     (%r12,%r10,8), %rbx # rbx = &A[k*n]

    xorl    %r8d, %r8d          # r8 = j = 0
.Ldot_loop:
    cmpl    %r15d, %r8d
    jge     .Ldot_done
    # Load L(i,j) and L(k,j)
    lea     (%rcx,%r8,8), %rdx  # &A[i*n + j]
    movsd   (%rdx), %xmm3
    lea     (%rbx,%r8,8), %rdx  # &A[k*n + j]
    movsd   (%rdx), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    incl    %r8d
    jmp     .Ldot_loop

.Ldot_done:
    # xmm0 = A(i,k), xmm2 = dot product, xmm1 = L(k,k)
    subsd   %xmm2, %xmm0
    # Divide by L(k,k)
    divsd   %xmm1, %xmm0
    # Store to A(i,k)
    # &A(i,k) = r12 + (i*n + k)
    # We clobbered rax. Recompute or save.
    # Let's save i*n + k before the dot product loop, or recompute.
    movq    %r14, %rcx
    movq    %r11, %rax
    imulq   %rcx, %rax
    addq    %r15, %rax
    lea     (%r12,%rax,8), %rdx
    movsd   %xmm0, (%rdx)

    incl    %r11d
    jmp     .Lrow_loop

.Lnext_k:
    incl    %eax                # k++
    jmp     .Lmain_loop

.Ldone:
    xorl    %eax, %eax          # return 0

.Lret:
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size cholesky, .-cholesky
