# long lu(long n, double *A, long *ipiv)
#
# rdi = n, rsi = A, rdx = ipiv
#
# Computes PA = LU with partial pivoting.
# A is overwritten: A_ij = L_ij for i>j, A_ij = U_ij for i<=j.
# ipiv[k] records the row swapped with row k at step k.
# Returns 0 on success, or k+1 for the first zero-pivot column k
# (continuing factorization with remaining columns).

.text
.globl lu
.type lu,@function
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r15         # r15 = n
    movq    %rsi, %r14         # r14 = A
    movq    %rdx, %r13         # r13 = ipiv

    xorq    %r12, %r12         # r12 = k = 0
    xorq    %rbp, %rbp         # rbp = result code (0 = ok so far)

.Lk_loop:
    cmpq    %r15, %r12
    jge     .Ldone

    movq    %r15, %rax
    shlq    $3, %rax           # rax = row stride in bytes = n*8

    # &A[k*n+k]
    movq    %r12, %rcx
    imulq   %r15, %rcx
    addq    %r12, %rcx
    leaq    (%r14,%rcx,8), %rbx    # rbx = &A[k*n+k]

    movq    %r12, %r8              # r8 = best row index, starts at k
    movq    %rbx, %r9              # r9 = pointer to best element
    movsd   (%rbx), %xmm1
    andpd   .Labsmask(%rip), %xmm1 # xmm1 = |best|

    movq    %r12, %r10             # r10 = scanning row index
    movq    %rbx, %r11             # r11 = pointer to A[r10*n+k]

.Lpivot_scan:
    incq    %r10
    cmpq    %r15, %r10
    jge     .Lpivot_done
    addq    %rax, %r11
    movsd   (%r11), %xmm3
    andpd   .Labsmask(%rip), %xmm3
    comisd  %xmm1, %xmm3
    jbe     .Lpivot_scan
    movapd  %xmm3, %xmm1
    movq    %r10, %r8
    movq    %r11, %r9
    jmp     .Lpivot_scan

.Lpivot_done:
    movq    %r8, (%r13,%r12,8)     # ipiv[k] = chosen row

    # Perform the row swap regardless of whether pivot is zero
    cmpq    %r12, %r8
    je      .Lno_swap

    movq    %r12, %rcx
    imulq   %r15, %rcx
    leaq    (%r14,%rcx,8), %rdi    # rdi = &A[k*n]

    movq    %r8, %rsi
    imulq   %r15, %rsi
    leaq    (%r14,%rsi,8), %rsi    # rsi = &A[r8*n]

    xorq    %rcx, %rcx
.Lswap_loop:
    cmpq    %r15, %rcx
    jge     .Lswap_done
    movsd   (%rdi,%rcx,8), %xmm6
    movsd   (%rsi,%rcx,8), %xmm7
    movsd   %xmm7, (%rdi,%rcx,8)
    movsd   %xmm6, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Lswap_loop
.Lswap_done:

.Lno_swap:
    # pivot value is now at A[k*n+k] = (%rbx), after swap
    movsd   (%rbx), %xmm4
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    jne     .Lnonzero_pivot

    # zero pivot: record first failing column (k+1), skip elimination, go to next k
    testq   %rbp, %rbp
    jnz     .Lnext_k
    leaq    1(%r12), %rbp
    jmp     .Lnext_k

.Lnonzero_pivot:
    movsd   (%rbx), %xmm0          # pivot value, located at A[k*n+k]

    movq    %r12, %r10             # r10 = row index i, starts at k
.Lelim_row_loop:
    incq    %r10
    cmpq    %r15, %r10
    jge     .Lelim_done

    # &A[i*n+k]
    movq    %r10, %rcx
    imulq   %r15, %rcx
    addq    %r12, %rcx
    leaq    (%r14,%rcx,8), %rdi    # rdi = &A[i*n+k]

    movsd   (%rdi), %xmm2
    divsd   %xmm0, %xmm2           # factor = A[i][k] / pivot
    movsd   %xmm2, (%rdi)          # store L factor

    leaq    8(%rbx), %r9           # r9 = &A[k*n+k+1]
    leaq    8(%rdi), %r11          # r11 = &A[i*n+k+1]

    movq    %r15, %r8
    subq    %r12, %r8
    decq    %r8                    # r8 = remaining column count (n-k-1)

    xorq    %rcx, %rcx
    movq    %r8, %rsi
    andq    $-4, %rsi              # rsi = count rounded down to mult of 4

    vbroadcastsd %xmm2, %ymm4      # ymm4 = factor in all 4 lanes

.Lvec_loop:
    cmpq    %rsi, %rcx
    jge     .Lvec_done
    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%r11,%rcx,8), %ymm2
    vmulpd  %ymm4, %ymm1, %ymm5
    vsubpd  %ymm5, %ymm2, %ymm6
    vmovupd %ymm6, (%r11,%rcx,8)
    addq    $4, %rcx
    jmp     .Lvec_loop
.Lvec_done:
    vzeroupper

.Lscalar_loop:
    cmpq    %r8, %rcx
    jge     .Lelim_row_done
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm2, %xmm1           # factor * A[k][j]
    movsd   (%r11,%rcx,8), %xmm3
    subsd   %xmm1, %xmm3
    movsd   %xmm3, (%r11,%rcx,8)
    incq    %rcx
    jmp     .Lscalar_loop
.Lelim_row_done:

    jmp     .Lelim_row_loop

.Lelim_done:
.Lnext_k:
    incq    %r12
    jmp     .Lk_loop

.Ldone:
    movq    %rbp, %rax

    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.size lu, .-lu
