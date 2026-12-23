    .text
    .globl lu
    .type lu, @function
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = A
    movq    %rdx, %r14          # r14 = ipiv
    xorq    %r15, %r15          # r15 = ret = 0

    pcmpeqd %xmm15, %xmm15      # build fabs mask in xmm15
    psrlq   $1, %xmm15
    pxor    %xmm14, %xmm14      # xmm14 = 0.0

    movq    %r12, %r9
    shlq    $3, %r9             # r9 = rowBytes = n*8

    movq    %r13, %r10          # r10 = rowK pointer = A + k*rowBytes (k=0)
    xorq    %rbx, %rbx          # rbx = k = 0

.Lk_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    leaq    (%r10,%rbx,8), %r8  # r8 = &A[k][k]
    movsd   (%r8), %xmm0
    andpd   %xmm15, %xmm0       # xmm0 = maxval = |A[k][k]|
    movq    %rbx, %r11          # r11 = piv = k

    leaq    (%r8,%r9), %rdx     # rdx = ptr to A[i][k], i=k+1
    leaq    1(%rbx), %rcx       # rcx = i = k+1
.Lpivot_loop:
    cmpq    %r12, %rcx
    jge     .Lpivot_done
    movsd   (%rdx), %xmm1
    andpd   %xmm15, %xmm1
    comisd  %xmm0, %xmm1        # compare xmm1 vs xmm0
    jbe     .Lpivot_skip
    movsd   %xmm1, %xmm0
    movq    %rcx, %r11
.Lpivot_skip:
    addq    %r9, %rdx
    incq    %rcx
    jmp     .Lpivot_loop
.Lpivot_done:
    movq    %r11, (%r14,%rbx,8) # ipiv[k] = piv

    ucomisd %xmm14, %xmm0       # is maxval == 0 ?
    je      .Lzero_pivot

    cmpq    %rbx, %r11
    je      .Lno_swap
    movq    %r11, %rax
    imulq   %r9, %rax
    addq    %r13, %rax          # rax = &A[piv][0]
    movq    %r10, %rcx          # rcx = &A[k][0]
    movq    %rax, %rdx          # rdx = &A[piv][0]
    xorq    %r8, %r8
.Lswap_loop:
    cmpq    %r12, %r8
    jge     .Lswap_done
    movq    (%rcx), %rsi
    movq    (%rdx), %rdi
    movq    %rdi, (%rcx)
    movq    %rsi, (%rdx)
    addq    $8, %rcx
    addq    $8, %rdx
    incq    %r8
    jmp     .Lswap_loop
.Lswap_done:
.Lno_swap:
    leaq    (%r10,%rbx,8), %r8  # r8 = &A[k][k]  (after possible swap)
    movsd   (%r8), %xmm2        # xmm2 = pivot value

    leaq    1(%rbx), %rcx       # rcx = i = k+1
    leaq    (%r10,%r9), %r11    # r11 = &A[k+1][0]
.Lelim_i_loop:
    cmpq    %r12, %rcx
    jge     .Lelim_i_done
    leaq    (%r11,%rbx,8), %rax # rax = &A[i][k]
    movsd   (%rax), %xmm3
    divsd   %xmm2, %xmm3        # factor = A[i][k] / pivot
    movsd   %xmm3, (%rax)       # A[i][k] = factor

    leaq    8(%rax), %rdx       # rdx = &A[i][k+1]
    leaq    8(%r8), %rsi        # rsi = &A[k][k+1]
    leaq    1(%rbx), %rdi       # rdi = j = k+1
.Lelim_j_loop:
    cmpq    %r12, %rdi
    jge     .Lelim_j_done
    movsd   (%rsi), %xmm4
    mulsd   %xmm3, %xmm4        # xmm4 = factor * A[k][j]
    movsd   (%rdx), %xmm5
    subsd   %xmm4, %xmm5        # xmm5 = A[i][j] - factor*A[k][j]
    movsd   %xmm5, (%rdx)
    addq    $8, %rdx
    addq    $8, %rsi
    incq    %rdi
    jmp     .Lelim_j_loop
.Lelim_j_done:
    addq    %r9, %r11
    incq    %rcx
    jmp     .Lelim_i_loop
.Lelim_i_done:
    jmp     .Lnext_k

.Lzero_pivot:
    testq   %r15, %r15
    jnz     .Lnext_k
    leaq    1(%rbx), %r15

.Lnext_k:
    addq    %r9, %r10
    incq    %rbx
    jmp     .Lk_loop

.Ldone:
    movq    %r15, %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   lu, .-lu
