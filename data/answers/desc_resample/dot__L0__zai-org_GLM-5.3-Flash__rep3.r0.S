/* dot(n, x, y) — x86-64 GNU assembler, AT&T syntax, System V ABI.
 *
 * Runtime dispatch: uses AVX (checked via CPUID + XGETBV) when available,
 * otherwise falls back to plain SSE2 (baseline for x86-64). No AVX-512.
 * Vector loops use multiple accumulators; remainders are handled with
 * vector group iterations followed by a scalar cleanup loop.
 */

        .text
        .globl  dot
        .type   dot, @function

dot:
        push    %rbx                    /* callee-saved (cpuid clobbers rbx) */

        /* ---- CPU feature check: AVX + OS XMM/YMM state enabled ---- */
        mov     $1, %eax
        cpuid
        test    $0x10000000, %ecx       /* ECX bit 28: AVX */
        jz      .Lsse_entry
        xor     %ecx, %ecx
        xgetbv                          /* XCR0: bits 1|2 = XMM|YMM state */
        and     $0x6, %eax
        cmp     $0x6, %eax
        jne     .Lsse_entry
        mov     %rdi, %rbx              /* n */
        jmp     .Lavx_start

.Lsse_entry:
        mov     %rdi, %rbx              /* n */

/* ---------------- SSE2 path ---------------- */
.Lsse_start:
        xorpd   %xmm4, %xmm4            /* accumulators */
        xorpd   %xmm5, %xmm5
        xor     %eax, %eax              /* i */
        mov     %rbx, %rcx
        shr     $3, %rcx                /* number of 8-element blocks */
        jz      .Lsse_rem
.Lsse_loop:
        movupd  (%rsi,%rax,8), %xmm0
        movupd  16(%rsi,%rax,8), %xmm1
        mulpd   (%rdx,%rax,8), %xmm0
        mulpd   16(%rdx,%rax,8), %xmm1
        addpd   %xmm0, %xmm4
        addpd   %xmm1, %xmm5
        add     $8, %rax
        dec     %rcx
        jnz     .Lsse_loop
.Lsse_rem:
        addpd   %xmm5, %xmm4            /* horizontal sum -> xmm0 */
        movhlps %xmm4, %xmm0
        addsd   %xmm4, %xmm0
        mov     %rbx, %rcx
        and     $7, %rcx                /* remaining elements */
        jz      .Ldone
.Lsse_g2:                               /* groups of 2 */
        cmp     $2, %rcx
        jb      .Lsse_scalar
        movupd  (%rsi,%rax,8), %xmm1
        mulpd   (%rdx,%rax,8), %xmm1
        movhlps %xmm1, %xmm2
        addsd   %xmm2, %xmm1            /* low = x[i]*y[i] + x[i+1]*y[i+1] */
        addsd   %xmm1, %xmm0
        add     $2, %rax
        sub     $2, %rcx
        jnz     .Lsse_g2
.Lsse_scalar:                           /* 0 or 1 element left */
        test    %rcx, %rcx
        jz      .Ldone
.Lsse_sloop:
        movsd   (%rsi,%rax,8), %xmm1
        mulsd   (%rdx,%rax,8), %xmm1
        addsd   %xmm1, %xmm0
        inc     %rax
        dec     %rcx
        jnz     .Lsse_sloop
        jmp     .Ldone

/* ---------------- AVX path ---------------- */
.Lavx_start:
        vxorpd  %ymm4, %ymm4, %ymm4     /* accumulators */
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        xor     %eax, %eax              /* i */
        mov     %rbx, %rcx
        shr     $4, %rcx                /* number of 16-element blocks */
        jz      .Lavx_rem
.Lavx_loop:
        vmovupd (%rsi,%rax,8), %ymm0
        vmovupd 32(%rsi,%rax,8), %ymm1
        vmovupd 64(%rsi,%rax,8), %ymm2
        vmovupd 96(%rsi,%rax,8), %ymm3
        vmulpd  (%rdx,%rax,8), %ymm0, %ymm0
        vmulpd  32(%rdx,%rax,8), %ymm1, %ymm1
        vmulpd  64(%rdx,%rax,8), %ymm2, %ymm2
        vmulpd  96(%rdx,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5
        vaddpd  %ymm2, %ymm6, %ymm6
        vaddpd  %ymm3, %ymm7, %ymm7
        add     $16, %rax
        dec     %rcx
        jnz     .Lavx_loop
.Lavx_rem:                              /* horizontal sum of ymm4..7 -> xmm0 */
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     /* (p0+p2, p1+p3) */
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* total */
        mov     %rbx, %rcx
        and     $15, %rcx               /* remaining elements */
        jz      .Ldone_v
.Lavx_g4:                               /* groups of 4 */
        cmp     $4, %rcx
        jb      .Lavx_scalar
        vmovupd (%rsi,%rax,8), %ymm1
        vmulpd  (%rdx,%rax,8), %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1     /* (s0+s2, s1+s3) */
        vpermilpd $1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1     /* s0+s1+s2+s3 */
        vaddsd  %xmm1, %xmm0, %xmm0
        add     $4, %rax
        sub     $4, %rcx
        jnz     .Lavx_g4
.Lavx_scalar:                           /* 0..3 elements left */
        test    %rcx, %rcx
        jz      .Ldone_v
.Lavx_sloop:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %rax
        dec     %rcx
        jnz     .Lavx_sloop
.Ldone_v:
        vzeroupper                      /* avoid SSE/AVX transition penalties */
.Ldone:
        pop     %rbx
        ret

        .size   dot, .-dot
