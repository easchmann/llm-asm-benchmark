#ChoLesky decomposition in-place, row-major, AT&T syntax, System V AMD64.
#
# long cholesky(long n, double *A)
#   rdi = n, rsi = A
#   A[i*n + j], element size 8 bytes
#
# Row-oriented right-looking algorithm:
#   for i = 0..n-1
#     for j = 0..i
#       sum = A[i][j] - sum_{k=0}^{j-1} L[i][k]*L[j][k]
#       i==j : sum <= 0 -> return i+1 ; else A[i][i] = sqrt(sum)
#       j<i  : A[i][j] = sum / L[j][j]
#   return 0
#
# The dot product is done with AVX (4 doubles per iteration) plus a
# scalar cleanup so that no element with k >= j is ever touched.

    .text
    .p2align 4
    .globl  cholesky
    .type   cholesky, @function
cholesky:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15          # r15 = n
    mov     %rsi, %r14          # r14 = A
    xor     %r12d, %r12d        # r12 = i = 0

.Lrow_loop:
    # r13 = &A[i*n]  (row i base)
    mov     %r12, %rax
    imul    %r15, %rax
    lea     (%r14,%rax,8), %r13
    xor     %ebx, %ebx          # rbx = j = 0

.Lcol_loop:
    # xmm0 = sum = A[i][j]
    vmovsd  (%r13,%rbx,8), %xmm0
    # r10 = &A[j*n]  (row j base)
    mov     %rbx, %rax
    imul    %r15, %rax
    lea     (%r14,%rax,8), %r10

    vxorpd  %ymm1, %ymm1, %ymm1 # ymm1 = dot accumulator = 0
    xor     %ecx, %ecx          # rcx = k = 0

.Lvec_loop:
    mov     %rbx, %rdx
    sub     %rcx, %rdx          # rdx = j - k  (elements remaining)
    cmp     $4, %rdx
    jl      .Lscalar_tail
    vmovupd (%r13,%rcx,8), %ymm2    # L[i][k..k+3]
    vmovupd (%r10,%rcx,8), %ymm3    # L[j][k..k+3]
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add     $4, %rcx
    jmp     .Lvec_loop

.Lscalar_tail:
    cmp     %rbx, %rcx
    jge     .Ldot_done
.Ltail_loop:
    vmovsd  (%r13,%rcx,8), %xmm4
    vmovsd  (%r10,%rcx,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vsubsd  %xmm4, %xmm0, %xmm0
    inc     %rcx
    cmp     %rbx, %rcx
    jl      .Ltail_loop

.Ldot_done:
    # horizontal sum of the 4 accumulator lanes
    vextractf128 $1, %ymm1, %xmm2          # xmm2 = [c, d]
    vaddpd  %xmm2, %xmm1, %xmm1            # xmm1 = [a+c, b+d]
    vunpckhpd %xmm1, %xmm1, %xmm2          # xmm2 = [b+d, ...]
    vaddsd  %xmm2, %xmm1, %xmm1            # xmm1[0] = (a+c)+(b+d)
    vsubsd  %xmm1, %xmm0, %xmm0            # sum -= dot

    cmp     %r12, %rbx                     # j == i ?
    je      .Ldiag

.Loffdiag:
    # A[i][j] = sum / L[j][j]
    vdivsd  (%r10,%rbx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rbx,8)
    jmp     .Lnext_j

.Ldiag:
    vxorpd  %xmm5, %xmm5, %xmm5
    vcomisd %xmm5, %xmm0                   # sum <= 0 (or NaN) ?
    jbe     .Lfail
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rbx,8)           # A[i][i] = sqrt(sum)

.Lnext_j:
    inc     %rbx
    cmp     %r12, %rbx                     # j <= i ?
    jle     .Lcol_loop

.Lrow_done:
    inc     %r12
    cmp     %r15, %r12                     # i < n ?
    jl      .Lrow_loop

    xor     %eax, %eax                     # return 0

.Lret:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.Lfail:
    lea     1(%r12), %rax                  # return i + 1
    jmp     .Lret

    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
