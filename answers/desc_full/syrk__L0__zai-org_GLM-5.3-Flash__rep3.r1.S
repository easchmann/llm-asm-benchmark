# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes, for every i in [0,n) and every j <= i:
#   C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]
# C: n x n row-major, A: n x m row-major, only lower triangle (incl. diag) touched.
#
# GNU assembler, AT&T syntax, x86-64 SysV. Uses AVX/AVX2/FMA (no AVX-512).

    .text
    .globl  syrk
    .type   syrk, @function
    .p2align 5
syrk:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8               # r8  = n
    mov     %rsi, %r9               # r9  = m
    mov     %rdx, %r10              # r10 = C
    mov     %rcx, %r11              # r11 = A
    vmovaps %xmm0, %xmm8            # xmm8  = alpha
    vmovaps %xmm1, %xmm9            # xmm9  = beta
    vbroadcastsd %xmm8, %ymm10      # ymm10 = alpha broadcast
    vbroadcastsd %xmm9, %ymm11      # ymm11 = beta broadcast
    lea     -4(%r9), %r15           # r15 = m-4 (last full 4-lane block start)

    xor     %edi, %edi              # i = 0
.Li_loop:
    mov     %rdi, %rax
    imul    %r8, %rax
    lea     (%r10,%rax,8), %rsi     # rsi = C + i*n      (row i of C)
    lea     1(%rdi), %rax           # rax = i+1          (one past last j)
    xor     %ecx, %ecx              # j = 0

.Lgroup_check:
    lea     4(%rcx), %rbx
    cmp     %rax, %rbx
    ja      .Ltail_check            # j+4 > i+1  -> handle remaining singly

    # ---------------- block of 4 columns j .. j+3 ----------------
    mov     %rdi, %rbp
    imul    %r9, %rbp
    lea     (%r11,%rbp,8), %rdx     # rdx = A + i*m      (row i of A)
    mov     %rcx, %rbx
    imul    %r9, %rbx
    lea     (%r11,%rbx,8), %rbp     # rbp = A + (j+0)*m
    lea     (%rbp,%r9,8), %r12      # r12 = A + (j+1)*m
    lea     (%r12,%r9,8), %r13      # r13 = A + (j+2)*m
    lea     (%r13,%r9,8), %r14      # r14 = A + (j+3)*m

    vxorpd  %ymm1, %ymm1, %ymm1     # acc0
    vxorpd  %ymm2, %ymm2, %ymm2     # acc1
    vxorpd  %ymm3, %ymm3, %ymm3     # acc2
    vxorpd  %ymm4, %ymm4, %ymm4     # acc3
    xor     %ebx, %ebx              # k = 0
.Lg_k:
    cmp     %r15, %rbx
    jg      .Lg_tail
    vmovupd (%rdx), %ymm0           # A[i, k..k+3]
    vmovupd (%rbp), %ymm5
    vfmadd231pd %ymm5, %ymm0, %ymm1
    vmovupd (%r12), %ymm5
    vfmadd231pd %ymm5, %ymm0, %ymm2
    vmovupd (%r13), %ymm5
    vfmadd231pd %ymm5, %ymm0, %ymm3
    vmovupd (%r14), %ymm5
    vfmadd231pd %ymm5, %ymm0, %ymm4
    add     $32, %rdx
    add     $32, %rbp
    add     $32, %r12
    add     $32, %r13
    add     $32, %r14
    add     $4, %rbx
    jmp     .Lg_k
.Lg_tail:                           # remaining k (m mod 4), one at a time
    cmp     %r9, %rbx
    jge     .Lg_reduce
    # scalar FMA into lane 0 only so that the 4-lane reduction counts
    # the tail contribution exactly once
    vmovsd  (%rdx), %xmm0           # A[i,k]
    vmovsd  (%rbp), %xmm5           # A[j+0,k]
    vfmadd231sd %xmm5, %xmm0, %xmm1
    vmovsd  (%r12), %xmm5
    vfmadd231sd %xmm5, %xmm0, %xmm2
    vmovsd  (%r13), %xmm5
    vfmadd231sd %xmm5, %xmm0, %xmm3
    vmovsd  (%r14), %xmm5
    vfmadd231sd %xmm5, %xmm0, %xmm4
    add     $8, %rdx
    add     $8, %rbp
    add     $8, %r12
    add     $8, %r13
    add     $8, %r14
    inc     %rbx
    jmp     .Lg_tail
.Lg_reduce:                         # reduce the four accumulators to lanes
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm1, %xmm5, %xmm5
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm2, %xmm6, %xmm6
    vextractf128 $1, %ymm3, %xmm7
    vaddpd  %xmm3, %xmm7, %xmm7
    vextractf128 $1, %ymm4, %xmm2
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm5, %xmm5, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5     # dot for j+0
    vunpckhpd %xmm6, %xmm6, %xmm1
    vaddsd  %xmm1, %xmm6, %xmm6     # dot for j+1
    vunpckhpd %xmm7, %xmm7, %xmm1
    vaddsd  %xmm1, %xmm7, %xmm7     # dot for j+2
    vunpckhpd %xmm2, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2     # dot for j+3
    vunpcklpd %xmm6, %xmm5, %xmm5   # xmm5 = [d0, d1]
    vunpcklpd %xmm2, %xmm7, %xmm7   # xmm7 = [d2, d3]
    vinsertf128 $1, %xmm7, %ymm5, %ymm1   # ymm1 = [d0, d1, d2, d3]
    vmulpd  %ymm10, %ymm1, %ymm1    # alpha * dots
    vmovupd (%rsi,%rcx,8), %ymm5    # C[i, j..j+3]
    vfmadd231pd %ymm11, %ymm5, %ymm1  # += C * beta
    vmovupd %ymm1, (%rsi,%rcx,8)
    add     $4, %rcx
    jmp     .Lgroup_check

.Ltail_check:
    cmp     %rax, %rcx
    jge     .Lnext_i

    # ---------------- single column j ----------------
    mov     %rdi, %rbx
    imul    %r9, %rbx
    lea     (%r11,%rbx,8), %rdx     # rdx = A + i*m
    mov     %rcx, %rbx
    imul    %r9, %rbx
    lea     (%r11,%rbx,8), %rbp     # rbp = A + j*m
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %ebx, %ebx
.Ls_k:
    cmp     %r15, %rbx
    jg      .Ls_tail
    vmovupd (%rdx), %ymm0
    vmovupd (%rbp), %ymm5
    vfmadd231pd %ymm5, %ymm0, %ymm1
    add     $32, %rdx
    add     $32, %rbp
    add     $4, %rbx
    jmp     .Ls_k
.Ls_tail:
    cmp     %r9, %rbx
    jge     .Ls_store
    # scalar FMA into lane 0 only (counted once by the lane reduction)
    vmovsd  (%rdx), %xmm0
    vmovsd  (%rbp), %xmm5
    vfmadd231sd %xmm5, %xmm0, %xmm1
    add     $8, %rdx
    add     $8, %rbp
    inc     %rbx
    jmp     .Ls_tail
.Ls_store:
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm1, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5     # dot(i,j)
    vmulsd  %xmm8, %xmm5, %xmm5     # alpha * dot
    vmovsd  (%rsi,%rcx,8), %xmm6
    vmulsd  %xmm9, %xmm6, %xmm6     # beta * C[i,j]
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rsi,%rcx,8)
    inc     %rcx
    jmp     .Ltail_check

.Lnext_i:
    inc     %rdi
    cmp     %r8, %rdi
    jl      .Li_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.Lend:
    .size   syrk, .Lend-syrk
