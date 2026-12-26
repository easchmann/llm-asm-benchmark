# long lu(long n, double *A, long *ipiv)
# LU factorization with partial pivoting, row-major, in place.
# P A = L U ; on return A holds L (below diag) and U (diag and above).
# Returns k+1 (1-based) of the first step whose pivot column was entirely
# zero, or 0 if no such step.
#
# GNU assembler, AT&T syntax, System V x86-64.  Uses AVX (256-bit) only.

    .text
    .globl  lu
    .type   lu, @function
    .p2align 4
lu:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              # rbx = n
    mov     %rsi, %r12              # r12 = A
    mov     %rdx, %r13              # r13 = ipiv
    xor     %r14d, %r14d            # r14 = k = 0
    xor     %r15d, %r15d            # r15 = result (0 unless singular step seen)

.Louter:
    cmp     %rbx, %r14              # k >= n ?
    jge     .Ldone

    # ---- row k base pointer: rbp = A + k*n -------------------------------
    mov     %r14, %rax
    imul    %rbx, %rax              # rax = k*n
    lea     (%r12,%rax,8), %rbp     # rbp = &A[k][0]

    # ---- pivot search in column k, rows i = k..n-1 -----------------------
    lea     (%rbp,%r14,8), %rcx     # rcx = &A[k][k]
    vmovsd  (%rcx), %xmm0
    vandpd  .Labsmask(%rip), %xmm0, %xmm0   # |A[k][k]|
    mov     %r14, %r8               # r8 = p (pivot row index) = k
    lea     (%rcx,%rbx,8), %rsi     # rsi = &A[k+1][k]
    lea     1(%r14), %r9            # r9 = i = k+1
.Lscan:
    cmp     %rbx, %r9               # i >= n ?
    jge     .Lscan_done
    vmovsd  (%rsi), %xmm1
    vandpd  .Labsmask(%rip), %xmm1, %xmm1   # |A[i][k]|
    vucomisd %xmm0, %xmm1           # |A[i][k]| vs current max (strict > keeps smallest index)
    jbe     .Lscan_noupd
    vmovapd %xmm1, %xmm0
    mov     %r9, %r8                # p = i
.Lscan_noupd:
    lea     (%rsi,%rbx,8), %rsi     # next row (stride n doubles)
    inc     %r9
    jmp     .Lscan
.Lscan_done:

    # ---- record ipiv[k] = p ----------------------------------------------
    mov     %r8, (%r13,%r14,8)

    # ---- singular column? (max abs == 0) ---------------------------------
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0
    jne     .Lhave_pivot
    test    %r15, %r15              # only first occurrence is reported
    jnz     .Lnext_k
    lea     1(%r14), %rax
    mov     %rax, %r15              # result = k + 1
    jmp     .Lnext_k

.Lhave_pivot:
    # ---- swap rows k and p (full rows, n doubles) ------------------------
    cmp     %r14, %r8
    je      .Lnoswap
    mov     %r8, %rax
    sub     %r14, %rax              # rax = p - k
    imul    %rbx, %rax              # (p-k)*n
    lea     (%rbp,%rax,8), %rsi     # rsi = row p base
    xor     %ecx, %ecx              # element offset
.Lswapv:
    lea     4(%rcx), %rax
    cmp     %rbx, %rax
    jg      .Lswaps
    vmovupd (%rbp,%rcx,8), %ymm1
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd %ymm1, (%rsi,%rcx,8)
    vmovupd %ymm2, (%rbp,%rcx,8)
    add     $4, %rcx
    jmp     .Lswapv
.Lswaps:
    cmp     %rbx, %rcx
    jge     .Lswapdone
    vmovsd  (%rbp,%rcx,8), %xmm1
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmovsd  %xmm1, (%rsi,%rcx,8)
    vmovsd  %xmm2, (%rbp,%rcx,8)
    inc     %rcx
    jmp     .Lswaps
.Lswapdone:
.Lnoswap:

    # ---- xmm3 = pivot value A[k][k] (signed), broadcast ------------------
    lea     (%rbp,%r14,8), %rcx
    vmovsd  (%rcx), %xmm3
    vbroadcastsd %xmm3, %ymm4

    # ---- scale row k, columns j = k+1..n-1 : A[k][j] /= A[k][k] ----------
    lea     1(%r14), %rcx
.Lscalev:
    lea     4(%rcx), %rax
    cmp     %rbx, %rax
    jg      .Lscales
    vmovupd (%rbp,%rcx,8), %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%rcx,8)
    add     $4, %rcx
    jmp     .Lscalev
.Lscales:
    cmp     %rbx, %rcx
    jge     .Lscaledone
    vmovsd  (%rbp,%rcx,8), %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rcx,8)
    inc     %rcx
    jmp     .Lscales
.Lscaledone:

    # ---- elimination: for i = k+1..n-1 -----------------------------------
    lea     (%rbp,%rbx,8), %rsi     # rsi = row (k+1) base
    lea     1(%r14), %r9            # r9 = i = k+1
.Lelim:
    cmp     %rbx, %r9
    jge     .Lnext_k
    lea     (%rsi,%r14,8), %rcx     # rcx = &A[i][k]
    vmovsd  (%rcx), %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0     # f = A[i][k] / U[k][k]
    vmovsd  %xmm0, (%rcx)           # store L multiplier
    vbroadcastsd %xmm0, %ymm5
    lea     1(%r14), %r10           # r10 = j = k+1
.Linv:
    lea     4(%r10), %rax
    cmp     %rbx, %rax
    jg      .Lins
    vmovupd (%rbp,%r10,8), %ymm1    # U row values
    vmulpd  %ymm5, %ymm1, %ymm1     # f * A[k][j]
    vmovupd (%rsi,%r10,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2     # A[i][j] -= f*A[k][j]
    vmovupd %ymm2, (%rsi,%r10,8)
    add     $4, %r10
    jmp     .Linv
.Lins:
    cmp     %rbx, %r10
    jge     .Lelim_next
    vmovsd  (%rbp,%r10,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rsi,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r10,8)
    inc     %r10
    jmp     .Lins
.Lelim_next:
    lea     (%rsi,%rbx,8), %rsi     # next row
    inc     %r9
    jmp     .Lelim

.Lnext_k:
    inc     %r14
    jmp     .Louter

.Ldone:
    vzeroupper
    mov     %r15, %rax
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .rodata
    .align  8
.Labsmask:
    .quad   0x7fffffffffffffff      # mask to take |x| of a double
