/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * x86-64 System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *   repeat tsteps times:
 *       for i in 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *       for i in 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * Elements 0 and n-1 of both arrays are boundary values: they are only
 * read, never written.  A and B do not overlap.
 *
 * Implementation:
 *   - AVX2 path  : 4 doubles per iteration (256-bit vectors)
 *   - SSE2 path  : 2 doubles per iteration (128-bit vectors)
 *   selected at run time with CPUID / XGETBV (so it also runs on
 *   machines without AVX2).
 *
 *   The vector loops use unaligned loads/stores and read only inside the
 *   arrays; the remaining 0..3 elements are handled by a scalar loop.
 *   Every element is computed as ((a + b) + c) / 3 with a real IEEE
 *   division, exactly like the scalar C version (bitwise identical).
 *
 *   Leaf function: only caller saved registers are used (rbx is saved
 *   because CPUID clobbers it), no other function is called.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

jacobi1d:
        test    %rdi, %rdi                 /* tsteps <= 0  -> nothing to do */
        jle     .Lexit
        cmp     $3, %rsi                   /* n < 3        -> nothing to do */
        jl      .Lexit

        mov     %rdi, %r8                  /* r8  = tsteps (loop counter) */
        mov     %rsi, %r9                  /* r9  = n                     */
        mov     %rdx, %r10                 /* r10 = A                     */
        mov     %rcx, %r11                 /* r11 = B                     */

        push    %rbx                       /* CPUID destroys rbx          */

        /* ---- feature test: AVX2 + OS support for 256-bit state ---- */
        mov     $0, %eax
        cpuid
        cmp     $7, %eax                   /* is leaf 7 available?        */
        jb      .Lsse2

        mov     $1, %eax
        cpuid
        mov     %ecx, %eax
        and     $0x18000000, %eax          /* OSXSAVE (27) | AVX (28)     */
        cmp     $0x18000000, %eax
        jne     .Lsse2
        xor     %ecx, %ecx
        xgetbv
        and     $6, %eax                   /* XMM (1) | YMM (2) state     */
        cmp     $6, %eax
        jne     .Lsse2

        mov     $7, %eax
        xor     %ecx, %ecx
        cpuid
        bt      $5, %ebx                   /* AVX2                        */
        jnc     .Lsse2

/* =====================================================================
 *  AVX2 path: 4 doubles per iteration
 * ================================================================== */
        vzeroupper

        lea     -2(%r9), %rax              /* m  = n - 2                  */
        mov     %rax, %rcx
        shr     $2, %rcx                   /* rcx = m / 4  (vector count) */
        and     $3, %eax
        mov     %eax, %edx                 /* rdx = m % 4  (scalar tail)  */

        vbroadcastsd .Lthree(%rip), %ymm6  /* 3.0 in all 4 lanes          */

        .p2align 4
.Lv_time:                                  /* ---------- one time step --- */

        /* ---- pass 1:  B <- (A[i-1] + A[i] + A[i+1]) / 3 ---- */
        mov     $1, %eax                   /* i = 1                       */

        mov     %rcx, %rsi
        test    %rsi, %rsi
        jz      .Lv_t1
        .p2align 4
.Lv_v1:
        vmovupd -8(%r10,%rax,8), %ymm0     /* A[i-1] .. A[i+2]            */
        vmovupd  (%r10,%rax,8), %ymm1      /* A[i  ] .. A[i+3]            */
        vmovupd  8(%r10,%rax,8), %ymm2     /* A[i+1] .. A[i+4]            */
        vaddpd  %ymm1, %ymm0, %ymm0        /* (a + b)                     */
        vaddpd  %ymm2, %ymm0, %ymm0        /* (a + b) + c                 */
        vdivpd  %ymm6, %ymm0, %ymm0        /* / 3                         */
        vmovupd %ymm0, (%r11,%rax,8)       /* B[i] .. B[i+3]              */
        add     $4, %rax
        dec     %rsi
        jnz     .Lv_v1
.Lv_t1:
        mov     %rdx, %rsi
        test    %rsi, %rsi
        jz      .Lv_p2
        .p2align 4
.Lv_s1:
        movsd  -8(%r10,%rax,8), %xmm0
        addsd   (%r10,%rax,8), %xmm0
        addsd   8(%r10,%rax,8), %xmm0
        divsd   %xmm6, %xmm0
        movsd   %xmm0, (%r11,%rax,8)
        inc     %rax
        dec     %rsi
        jnz     .Lv_s1

.Lv_p2:
        /* ---- pass 2:  A <- (B[i-1] + B[i] + B[i+1]) / 3 ---- */
        mov     $1, %eax

        mov     %rcx, %rsi
        test    %rsi, %rsi
        jz      .Lv_t2
        .p2align 4
.Lv_v2:
        vmovupd -8(%r11,%rax,8), %ymm0
        vmovupd  (%r11,%rax,8), %ymm1
        vmovupd  8(%r11,%rax,8), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm6, %ymm0, %ymm0
        vmovupd %ymm0, (%r10,%rax,8)       /* A[i] .. A[i+3]              */
        add     $4, %rax
        dec     %rsi
        jnz     .Lv_v2
.Lv_t2:
        mov     %rdx, %rsi
        test    %rsi, %rsi
        jz      .Lv_next
        .p2align 4
.Lv_s2:
        movsd  -8(%r11,%rax,8), %xmm0
        addsd   (%r11,%rax,8), %xmm0
        addsd   8(%r11,%rax,8), %xmm0
        divsd   %xmm6, %xmm0
        movsd   %xmm0, (%r10,%rax,8)
        inc     %rax
        dec     %rsi
        jnz     .Lv_s2

.Lv_next:
        dec     %r8
        jnz     .Lv_time

        vzeroupper
        jmp     .Ldone

/* =====================================================================
 *  SSE2 path: 2 doubles per iteration
 * ================================================================== */
.Lsse2:
        lea     -2(%r9), %rax              /* m = n - 2                   */
        mov     %rax, %rcx
        shr     $1, %rcx                   /* rcx = m / 2                 */
        and     $1, %eax
        mov     %eax, %edx                 /* rdx = m % 2                 */

        movupd  .Lthree(%rip), %xmm6       /* (3.0, 3.0)                  */

        .p2align 4
.Ls_time:                                  /* ---------- one time step --- */

        /* ---- pass 1 ---- */
        mov     $1, %eax

        mov     %rcx, %rsi
        test    %rsi, %rsi
        jz      .Ls_t1
        .p2align 4
.Ls_v1:
        movupd  -8(%r10,%rax,8), %xmm0     /* [A[i-1], A[i  ]]            */
        movupd   8(%r10,%rax,8), %xmm1     /* [A[i+1], A[i+2]]            */
        movapd  %xmm0, %xmm2
        shufpd  $1, %xmm1, %xmm2           /* [A[i  ], A[i+1]]            */
        addpd   %xmm2, %xmm0               /* (a + b)                     */
        addpd   %xmm1, %xmm0               /* (a + b) + c                 */
        divpd   %xmm6, %xmm0               /* / 3                         */
        movupd  %xmm0, (%r11,%rax,8)       /* [B[i], B[i+1]]              */
        add     $2, %rax
        dec     %rsi
        jnz     .Ls_v1
.Ls_t1:
        mov     %rdx, %rsi
        test    %rsi, %rsi
        jz      .Ls_p2
        .p2align 4
.Ls_s1:
        movsd  -8(%r10,%rax,8), %xmm0
        addsd   (%r10,%rax,8), %xmm0
        addsd   8(%r10,%rax,8), %xmm0
        divsd   %xmm6, %xmm0
        movsd   %xmm0, (%r11,%rax,8)
        inc     %rax
        dec     %rsi
        jnz     .Ls_s1

.Ls_p2:
        /* ---- pass 2 ---- */
        mov     $1, %eax

        mov     %rcx, %rsi
        test    %rsi, %rsi
        jz      .Ls_t2
        .p2align 4
.Ls_v2:
        movupd  -8(%r11,%rax,8), %xmm0
        movupd   8(%r11,%rax,8), %xmm1
        movapd  %xmm0, %xmm2
        shufpd  $1, %xmm1, %xmm2
        addpd   %xmm2, %xmm0
        addpd   %xmm1, %xmm0
        divpd   %xmm6, %xmm0
        movupd  %xmm0, (%r10,%rax,8)       /* [A[i], A[i+1]]              */
        add     $2, %rax
        dec     %rsi
        jnz     .Ls_v2
.Ls_t2:
        mov     %rdx, %rsi
        test    %rsi, %rsi
        jz      .Ls_next
        .p2align 4
.Ls_s2:
        movsd  -8(%r11,%rax,8), %xmm0
        addsd   (%r11,%rax,8), %xmm0
        addsd   8(%r11,%rax,8), %xmm0
        divsd   %xmm6, %xmm0
        movsd   %xmm0, (%r10,%rax,8)
        inc     %rax
        dec     %rsi
        jnz     .Ls_s2

.Ls_next:
        dec     %r8
        jnz     .Ls_time

/* ===================================================================== */
.Ldone:
        pop     %rbx
.Lexit:
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align 32
.Lthree:
        .double 3.0, 3.0, 3.0, 3.0

        .section .note.GNU-stack,"",@progbits
