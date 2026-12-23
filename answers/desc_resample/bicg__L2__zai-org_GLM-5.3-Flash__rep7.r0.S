# bicg: s = A^T * r,  q = A * p
#
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# A is n x m row-major.  s, p: length m; q, r: length n.
# GNU assembler, AT&T syntax, System V x86-64, no external calls.
# Uses AVX2 + FMA (no AVX-512).

    .text
    .globl  bicg
    .type   bicg, @function

# ---- helper macro: zero cnt doubles at ptr (clobbers rdi, rax, rcx) ----
.macro ZEROVEC ptr, cnt
    mov     \ptr, %rdi
    mov     \cnt, %rcx
    mov     %rcx, %rax
    shr     $2, %rcx
    jz      .Lzt\@
.Lzv\@:
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rcx
    jnz     .Lzv\@
.Lzt\@:
    and     $3, %eax
    jz      .Lzd\@
.Lzs\@:
    vmovsd  %xmm0, (%rdi)
    add     $8, %rdi
    dec     %eax
    jnz     .Lzs\@
.Lzd\@:
.endm

bicg:
    # fetch stack argument r (7th arg) before touching the stack
    mov     8(%rsp), %r10           # %r10 = r

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              # %rbx = m
    mov     %rsi, %r12              # %r12 = n
    mov     %rdx, %r13              # %r13 = A (base)
    mov     %rcx, %r14              # %r14 = s (base)
    mov     %r8,  %r15              # %r15 = q (base)
    # %r9 = p (kept throughout), %r10 = r (kept throughout)

    vxorps  %ymm0, %ymm0, %ymm0

    ZEROVEC %r14, %rbx              # zero s (m elements)
    ZEROVEC %r15, %r12              # zero q (n elements)

    mov     %rbx, %r8
    and     $3, %r8d                # %r8 = m & 3 (scalar tail count per row)

    # ---------------------------------------------------------------
    # q[i] = sum_j A[i][j] * p[j]
    # ---------------------------------------------------------------
    mov     %r15, %rdi              # cursor over q
    mov     %r12, %rsi              # row counter = n
.Lqrow:
    vxorps  %ymm1, %ymm1, %ymm1     # vector accumulator
    mov     %r13, %rdx              # walk A row
    mov     %r9,  %rcx              # walk p
    mov     %rbx, %rax
    shr     $2, %rax                # full 4-double blocks
    jz      .Lqtail
.Lqvec:
    vmovupd (%rdx), %ymm2           # A block
    vmovupd (%rcx), %ymm3           # p block
    vfmadd231pd %ymm3, %ymm2, %ymm1 # acc += A*p
    add     $32, %rdx
    add     $32, %rcx
    dec     %rax
    jnz     .Lqvec
.Lqtail:
    mov     %r8d, %eax
    test    %eax, %eax
    jz      .Lqstore
.Lqscal:                            # scalar tail (up to 3 elements)
    vmovsd  (%rdx), %xmm2
    vmovsd  (%rcx), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm1
    add     $8, %rdx
    add     $8, %rcx
    dec     %eax
    jnz     .Lqscal
.Lqstore:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1     # horizontal sum of 4 lanes
    vmovsd  %xmm1, (%rdi)
    add     $8, %rdi
    mov     %rbx, %rax
    shl     $3, %rax
    add     %rax, %r13              # advance A to next row
    dec     %rsi
    jnz     .Lqrow

    # ---------------------------------------------------------------
    # s[j] += A[i][j] * r[i]   for every row i  (s = A^T r)
    # ---------------------------------------------------------------
    mov     %r10, %rsi              # walks r
.Lsrow:
    vbroadcastsd (%rsi), %ymm4      # broadcast r[i] to all lanes
    mov     %r14, %rdi              # walk s
    mov     %r13, %rdx              # walk A row
    mov     %rbx, %rcx
    shr     $2, %rcx
    jz      .Lstail
.Lsvec:
    vmovupd (%rdx), %ymm3           # A block
    vmovupd (%rdi), %ymm2           # s block
    vfmadd231pd %ymm4, %ymm3, %ymm2 # s += A * r[i]
    vmovupd %ymm2, (%rdi)
    add     $32, %rdi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lsvec
.Lstail:
    mov     %r8d, %eax
    test    %eax, %eax
    jz      .Lsnext
.Lsscal:                            # scalar tail (up to 3 elements)
    vmovsd  (%rdx), %xmm3
    vmovsd  (%rdi), %xmm2
    vfmadd231sd %xmm4, %xmm3, %xmm2
    vmovsd  %xmm2, (%rdi)
    add     $8, %rdi
    add     $8, %rdx
    dec     %eax
    jnz     .Lsscal
.Lsnext:
    add     $8, %rsi                # next r element
    mov     %rbx, %rax
    shl     $3, %rax
    add     %rax, %r13              # advance A to next row
    dec     %r12
    jnz     .Lsrow

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.size   bicg, .-bicg
