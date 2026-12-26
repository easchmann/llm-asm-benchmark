# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Computes:
#   q[i] = sum_j A[i*m + j] * p[j]          (A * p)
#   s[j] = sum_i A[i*m + j] * r[i]          (A^T * r)
# GNU assembler, AT&T syntax, System V x86-64.
# Uses AVX1 (incl. vbroadcastsd from memory) only.

    .text
    .globl  bicg
    .type   bicg, @function
    .align  16
bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    sub     $8, %rsp

    # register map:
    #   rdi = m            (persists)
    #   rsi = n -> moved to r12 (row counter)
    #   rdx = A (current row base, advanced by m*8 each row)
    #   rcx = s (base pointer for scatter update)
    #   r8  = q (current q element, advanced by 8 each row)
    #   r9  = p (base, read-only)
    #   r12 = n (row counter)
    #   r13 = r (current r[i], advanced by 8 each row)
    #   r10, rax, rsi, r11 = scratch

    mov     64(%rbp), %r13          # pointer to r (7th argument, on stack)
    mov     %rsi, %r12              # row counter = n
    mov     %r9,  %rbx              # save p base

    # ------------------------------------------------------------------
    # Zero s[0..m-1]
    # ------------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rcx, %r11              # dest pointer = s
    mov     %rdi, %rax
    shr     $2, %rax                # number of 4-double chunks
    jz      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%r11)
    add     $32, %r11
    sub     $1, %rax
    jnz     .Lzero_vec
.Lzero_tail:
    mov     %rdi, %rax
    and     $3, %rax
    jz      .Lzero_done
    vxorpd  %xmm1, %xmm1, %xmm1
.Lzero_scalar:
    vmovsd  %xmm1, (%r11)
    add     $8, %r11
    sub     $1, %rax
    jnz     .Lzero_scalar
.Lzero_done:

    # ------------------------------------------------------------------
    # Main loop over rows i = 0..n-1
    # ------------------------------------------------------------------
.Lrows:
    # ---------------- q[i] = dot(A row i, p) ----------------
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rdx, %r10              # row pointer
    mov     %rdi, %rsi
    and     $-4, %rsi               # number of doubles covered by ymm loop
    xor     %eax, %eax              # j = 0
    cmp     %rsi, %rax
    jae     .Lq_tail
.Lq_vec:
    vmovupd (%r10,%rax,8), %ymm1
    vmovupd (%r9, %rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $4, %rax
    cmp     %rsi, %rax
    jb      .Lq_vec
.Lq_tail:
    mov     %rdi, %rsi
    and     $3, %rsi                # remainder count
    jz      .Lq_hsum
.Lq_scalar:
    vmovsd  (%r10,%rax,8), %xmm1
    vmovsd  (%r9, %rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $1, %rax
    sub     $1, %rsi
    jnz     .Lq_scalar
.Lq_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    add     $8, %r8                 # next q element

    # ---------------- s[j] += A[i][j] * r[i] ----------------
    vbroadcastsd (%r13), %ymm2     # broadcast r[i]
    add     $8, %r13               # advance r pointer
    mov     %rdx, %r10              # row pointer (rdx still points at row start)
    mov     %rdi, %rsi
    and     $-4, %rsi
    xor     %eax, %eax              # j = 0
    cmp     %rsi, %rax
    jae     .Ls_tail
.Ls_vec:
    vmovupd (%r10,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%rcx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %rsi, %rax
    jb      .Ls_vec
.Ls_tail:
    mov     %rdi, %rsi
    and     $3, %rsi
    jz      .Ls_next
.Ls_scalar:
    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rcx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)
    add     $1, %rax
    sub     $1, %rsi
    jnz     .Ls_scalar
.Ls_next:
    lea     (%rdx,%rdi,8), %rdx     # advance A to next row (rdx += m*8)
    sub     $1, %r12
    jnz     .Lrows

    vzeroupper
    add     $8, %rsp
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
