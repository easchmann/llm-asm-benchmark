/* bicg: s = A^T * r, q = A * p
 *   A is n x m, row-major. s,p have m elements; q,r have n elements.
 *
 * SysV AMD64 args:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
 *
 * Strategy (single pass over A to read each element only once):
 *   1. Zero s.
 *   2. For each row i:
 *        ri   = broadcast r[i]
 *        acc  = 0                         (vector accumulator for q[i])
 *        for j in steps of 4:
 *            a = A[i][j..j+3]
 *            s[j..j+3] += a * ri          (rank-1 update of s)
 *            acc         += a * p[j..j+3]
 *        q[i] = horizontal_sum(acc) + scalar remainder; also scalar-update s.
 * Uses AVX only (no FMA), unaligned accesses => works for all m,n >= 1.
 */
        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10           /* r */
        pushq   %rbx
        pushq   %r12

        /* ---------- zero s[0..m-1] ---------- */
        vxorpd  %ymm4, %ymm4, %ymm4
        movq    %rdi, %r12
        andq    $-4, %r12               /* m4 = m rounded down to multiple of 4 */
        xorl    %eax, %eax
.Lzv:
        cmpq    %r12, %rax
        jge     .Lzs
        vmovupd %ymm4, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lzv
.Lzs:
        cmpq    %rdi, %rax
        jge     .Lmain
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lzs

        /* ---------- main loop over rows ---------- */
.Lmain:
        xorl    %ebx, %ebx              /* i = 0 */
        movq    %rdx, %r11              /* row = &A[0][0] */
.Lrow:
        cmpq    %rsi, %rbx
        jge     .Ldone
        vbroadcastsd (%r10,%rbx,8), %ymm0       /* ymm0 = ri, ri, ri, ri */
        vxorpd  %ymm1, %ymm1, %ymm1             /* acc = 0 */
        xorl    %eax, %eax                      /* j = 0 */
.Lvec:
        cmpq    %r12, %rax
        jge     .Lreduce
        vmovupd (%r11,%rax,8), %ymm2            /* a = A[i][j..j+3] */
        vmulpd  %ymm0, %ymm2, %ymm3
        vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%rax,8)            /* s[j..j+3] += a * ri */
        vmulpd  (%r9,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1             /* acc += a * p[j..j+3] */
        addq    $4, %rax
        jmp     .Lvec
.Lreduce:
        /* horizontal sum of acc into xmm1 (low lane) */
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
.Ltail: /* scalar remainder j = m4 .. m-1 (rax == m4 here) */
        cmpq    %rdi, %rax
        jge     .Lstore
        vmovsd  (%r11,%rax,8), %xmm2            /* a = A[i][j] */
        vmulsd  %xmm0, %xmm2, %xmm3
        vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)            /* s[j] += a * ri */
        vmulsd  (%r9,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1             /* sum += a * p[j] */
        incq    %rax
        jmp     .Ltail
.Lstore:
        vmovsd  %xmm1, (%r8,%rbx,8)             /* q[i] = sum */
        incq    %rbx
        leaq    (%r11,%rdi,8), %r11             /* row += m */
        jmp     .Lrow
.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
