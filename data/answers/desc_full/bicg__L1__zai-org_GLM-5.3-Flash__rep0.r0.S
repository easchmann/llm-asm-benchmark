# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (no AVX-512). No calls, no stack frames beyond saved rbx.

    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4
bicg:
    # Stack at entry: [rsp] = return address, [rsp+8] = 7th arg (r)
    push    %rbx
    mov     16(%rsp), %rbx          # rbx = r (pointer, advanced per row)

    # ------------------------------------------------------------------
    # Zero s[0..m-1]
    # ------------------------------------------------------------------
    vxorpd  %ymm3, %ymm3, %ymm3
    mov     %rdi, %r11              # r11 = m (element counter)
    mov     %rcx, %r10              # r10 = running pointer into s
    cmp     $4, %r11
    jl      .Lz_tail
.Lz_vec:
    vmovupd %ymm3, (%r10)
    add     $32, %r10
    sub     $4, %r11
    cmp     $4, %r11
    jge     .Lz_vec
.Lz_tail:
    test    %r11, %r11
    jz      .Lz_done
.Lz_tloop:
    vmovsd  %xmm3, (%r10)
    add     $8, %r10
    dec     %r11
    jne     .Lz_tloop
.Lz_done:

    # ------------------------------------------------------------------
    # Main row loop: for i = 0 .. n-1
    #   rdx = A + i*m  (row base), r8 = q + i, rbx = r + i
    # ------------------------------------------------------------------
.Lrows:
    # ---------------- q[i] = sum_j A[i][j] * p[j] --------------------
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator (4 doubles)
    vxorpd  %xmm1, %xmm1, %xmm1     # scalar accumulator for tail
    mov     %rdi, %r11              # r11 = remaining count (m)
    xor     %rax, %rax              # rax = byte offset 8*j
    cmp     $4, %r11
    jl      .Lq_tail
.Lq_vec:
    vmovupd (%rdx,%rax), %ymm2
    vmulpd  (%r9,%rax), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $32, %rax
    sub     $4, %r11
    cmp     $4, %r11
    jge     .Lq_vec
.Lq_tail:
    test    %r11, %r11
    jz      .Lq_hadd
.Lq_tloop:
    vmovsd  (%rdx,%rax), %xmm2
    vmulsd  (%r9,%rax), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    add     $8, %rax
    dec     %r11
    jne     .Lq_tloop
.Lq_hadd:
    # horizontal add of ymm0 lanes, plus scalar tail
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2   # xmm2 = high lane of xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    add     $8, %r8

    # ---------------- s[j] += r[i] * A[i][j], j = 0..m-1 -------------
    vbroadcastsd (%rbx), %ymm3      # ymm3 = r[i] in all lanes
    add     $8, %rbx
    xor     %rax, %rax              # rax = byte offset 8*j
    mov     %rdi, %r11              # r11 = remaining count (m)
    cmp     $4, %r11
    jl      .Ls_tail
.Ls_vec:
    vmulpd  (%rdx,%rax), %ymm3, %ymm2   # ymm2 = r[i] * A[i][j..j+3]
    vaddpd  (%rcx,%rax), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rax)
    add     $32, %rax
    sub     $4, %r11
    cmp     $4, %r11
    jge     .Ls_vec
.Ls_tail:
    test    %r11, %r11
    jz      .Ls_next
.Ls_tloop:
    vmovsd  (%rdx,%rax), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  (%rcx,%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%rax)
    add     $8, %rax
    dec     %r11
    jne     .Ls_tloop
.Ls_next:
    lea     (%rdx,%rdi,8), %rdx     # advance to next row of A
    dec     %rsi
    jne     .Lrows

    pop     %rbx
    ret
    .size   bicg, .-bicg
