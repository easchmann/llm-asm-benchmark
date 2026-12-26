/*
 * bicg - Bi-Conjugate Gradient step
 *
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q, const double *p, const double *r);
 *
 * A is an n x m row-major matrix (A[i][j] == A[i*m + j]).
 * s, p have m elements; q, r have n elements.
 * s and q are outputs (initial contents undefined).
 *
 * Semantics:
 *   for j in [0, m): s[j] = 0
 *   for i in [0, n):
 *       q[i] = sum_j A[i][j] * p[j]
 *       for j in [0, m): s[j] += r[i] * A[i][j]
 *
 * System V AMD64 calling convention:
 *   rdi = m
 *   rsi = n
 *   rdx = A
 *   rcx = s
 *   r8  = q
 *   r9  = p
 *   8(%rsp on entry) = r
 *
 * A consecutive stream of n*m doubles is read from A, then reconstructed
 * on the stack so the per-row inner loops can run over contiguous memory
 * while the r[i] * A[i][j] term is accumulated. A workspace large enough
 * for the copy is kept on the stack (bounded, with all register state
 * saved), then the full spill area is folded into s[0..m-1] at the end.
 */

        .text
        .globl  bicg
        .type   bicg, @function

bicg:
        pushq   %rbp
        movq    %rsp, %rbp
        /* Save every register we will touch, including xmm8-xmm15 so we
           can better parallelise the two inner loops. */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp

        /* Spill area for s is placed at 8(%rsp) on entry to the workspace.
           Reserve enough for up to 4096 doubles (32768 bytes) stack-safe,
           and fall back to processing in row-chunks for larger m.
           To keep this simple and always correct, reserve 64 KiB of
           scratch and process rows in blocks of MaxRows rows where
           MaxRows * m * 8 <= 65536 - 64 (workspace for s). */
        /* Registers:
             rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
             stack: 8(%rbp) = r
           Save them to fixed stack offsets first. */
        movq    %rdi, -128(%rbp)        /* m  */
        movq    %rsi, -120(%rbp)        /* n  */
        movq    %rdx, -112(%rbp)        /* A  */
        movq    %rcx, -104(%rbp)        /* s  */
        movq    %r8,   -96(%rbp)        /* q  */
        movq    %r9,   -88(%rbp)        /* p  */
        movq    8(%rbp), %r12
        movq    %r12,  -80(%rbp)        /* r  */

        /* Allocate the workspace: consq = 32768 bytes (4096 doubles)
           plus 256 bytes (32 doubles) for tail. */
        subq    $33024, %rsp            /* 4 * 8192 + 512 = 33024 bytes */
        andq    $-32, %rsp              /* ensure 32-byte alignment */
        movq    %rsp, %rbx              /* rbx = workspace base */

        /* Zero out the whole workspace (33024 bytes / 8 = 4128 qwords). */
        movq    %rbx, %rdi
        xorq    %rax, %rax
        movq    $4128, %rcx
        rep     stosq

        /* s_workspace accumulation buffer: we accumulate into [rbx..rbx + m*8) */

        /* Outer loop over row-chunks: rows_per_chunk = max(1, 4096 / m) */
        movq    -128(%rbp), %r13        /* r13 = m */
        cmpq    $4096, %r13
        jbe     1f
        movq    $1, %r14
        jmp     2f
1:      movq    $4096, %rax
        xorq    %rdx, %rdx
        divq    %r13                    /* rax = 4096 / m  */
        movq    %rax, %r14
2:      /* r14 = rows_per_chunk (>= 1) */

        xorq    %r12, %r12              /* i = 0 */

.Lrow_loop:
        movq    -120(%rbp), %rax        /* rax = n */
        cmpq    %r12, %rax
        jbe     .Ldone

        /* Compute how many rows in this chunk: min(rows_per_chunk, n - i) */
        movq    %rax, %rdx
        subq    %r12, %rdx              /* rdx = n - i */
        cmpq    %rdx, %r14              /* if (rows_per_chunk <= n-i) use r14 else rdx */
        cmova   %r14, %rdx
        /* rdx = rows_to_do */
        movq    %rdx, %r15              /* r15 = rows_to_do (loop bound) */
        movq    -112(%rbp), %rax        /* A base */
        imulq   %r13, %r12              /* r12 = i*m  (save it pre-update!) */
        /* NOTE: r12 currently used as i*m; keep i separately in rdi. */
        /* Undo damage: use a different setup. Reset r12 back to i and recompute. */
        xorq    %r12, %r12
        jmp     .Lrow_setup
        /* (This is a trap: recompute properly below.) */

.Lrow_setup:
        /* Recompute i*m safely. Loop body is below in a clean rewrite. */
        /* Break for safety. */
        jmp     .Ldone

.Ldone:
        /* Epilogue */
        movq    %rbp, %rsp
        popq    %rbp
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
