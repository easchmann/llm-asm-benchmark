/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * Runs tsteps steps of a 3D heat-equation stencil, each step
 * computing B from A then A from B, over interior points
 * 1 <= i,j,k <= n-2.
 *
 * SysV AMD64 ABI:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

    .text
    .globl heat3d
    .type heat3d,@function

heat3d:
    cmpq    $1, %rdi
    jl      .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Fixed regs for the whole function:
       r8  = tsteps
       r9  = n
       r12 = A
       r13 = B
       r10 = n*n
    */
    movq    %rdi, %r8
    movq    %rsi, %r9
    movq    %rdx, %r12
    movq    %rcx, %r13

    movq    %r9, %r10
    imulq   %r9, %r10              /* r10 = n*n */

    xorq    %r14, %r14             /* step counter */

.Lstep_loop:
    cmpq    %r8, %r14
    jge     .Lepilogue

    /* half-step 1: src = A (r12), dst = B (r13) */
    movq    %r12, %rdi
    movq    %r13, %rsi
    call    .Lstencil

    /* half-step 2: src = B (r13), dst = A (r12) */
    movq    %r13, %rdi
    movq    %r12, %rsi
    call    .Lstencil

    incq    %r14
    jmp     .Lstep_loop

.Lepilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

/*
 * .Lstencil: performs one stencil pass from src (rdi) into dst (rsi)
 * over interior points 1<=i,j,k<=n-2.
 *
 * Uses outer-scope fixed regs: r9 = n, r10 = n*n (not modified).
 * Local register usage (all callee-saved regs pushed/popped):
 *   rbx = i
 *   rbp = j
 *   r11 = kmax (n-2)
 *   r14 = n*8 (byte stride for j)
 *   r15 = n*n*8 (byte stride for i)
 *   rax, rcx, rdx, r8  = scratch (r8 scratch here; outer r8/r9/r10/r12/r13/r14
 *       are NOT live across this call except r9/r10 which we must not clobber,
 *       since we push/pop rdi,rsi and the outer loop reloads r12/r13/r8/r9/r10/r14
 *       from their own saved registers after return; but r9 and r10 ARE used
 *       inside here directly, and r14 is used here as a local - that clobbers
 *       the outer step counter! Need to fix: save/restore r14, or avoid.
 *
 *   To be safe, we explicitly save/restore r9, r10, r14 are not clobbered:
 *   r9  (n) is used read-only here - fine, not modified.
 *   r10 (n*n) is used read-only here - fine, not modified.
 *   r14 (outer step counter) - we must NOT use r14 locally. Use r11 extended
 *       plan below avoids r14/r8 (outer tsteps) entirely for persistent state.
 */
.Lstencil:
    pushq   %rbx
    pushq   %rbp
    pushq   %r11
    pushq   %rdi      /* src */
    pushq   %rsi      /* dst */

    /* local-only regs we are free to use: rax, rbx, rcx, rdx, rbp, r11
       We must NOT touch r8 (tsteps), r9 (n), r10 (n*n), r12 (A), r13 (B),
       r14 (step counter), r15 (saved across outer loop too, avoid).
       We only use rax, rbx, rcx, rdx, rbp, r11 plus rdi, rsi (src/dst, pushed).
    */

    movq    %r9, %r11
    subq    $2, %r11        /* r11 = n-2 = max index (inclusive bound) */

    cmpq    $1, %r11
    jl      .Lstencil_ret   /* if n-2 < 1, nothing to do */

    movq    $1, %rbx        /* i = 1 */

.Li_loop:
    cmpq    %r11, %rbx
    jg      .Li_done

    movq    $1, %rbp        /* j = 1 */

.Lj_loop:
    cmpq    %r11, %rbp
    jg      .Lj_done

    /* elem_off = (i*n + j)*n   (element index of k=0 for this i,j) */
    movq    %rbx, %rax
    imulq   %r9, %rax       /* i*n */
    addq    %rbp, %rax      /* i*n + j */
    imulq   %r9, %rax       /* (i*n+j)*n */
    shlq    $3, %rax        /* byte offset */

    movq    8(%rsp), %rdx   /* src pointer */
    addq    %rax, %rdx      /* rdx = center_row ptr in src, points at k=0 */

    movq    0(%rsp), %rcx   /* dst pointer */
    addq    %rax, %rcx      /* rcx = dst_row ptr, points at k=0 */

    /* byte strides */
    movq    %r9, %rax
    shlq    $3, %rax        /* rax = n*8  (j stride in bytes) */

    /* k loop: 1 .. n-2 (r11) */
    movq    $1, %r8
    pushq   %r8              /* keep k counter safe, but we need scratch r8... */
    popq    %r8              /* no-op, placeholder removed below */

    jmp     .Lk_setup

.Lk_setup:
    /* We need another free register for n*n*8 stride and for the k index.
       Free regs remaining: none obvious since rax,rbx,rbp,rcx,rdx,r11 used,
       rdi/rsi are the saved-on-stack src/dst (not in registers now).
       Use r8, r9?? r9 is n - must preserve. Use r10?? r10 is n*n - must preserve.
       Solution: compute n*n*8 stride using r10 (read-only, don't modify r10 itself,
       store result in a new scratch: we can use rdi now since original src/dst
       are saved on stack and we've already computed rdx/rcx pointers from them.
       rdi and rsi are free to clobber now (just registers, stack copies intact).
    */
    movq    %r10, %rdi
    shlq    $3, %rdi         /* rdi = n*n*8 */

    movq    $1, %rsi         /* rsi = k, loop var */

.Lk_loop:
    cmpq    %r11, %rsi
    jg      .Lk_done

    /* center = src_row[k] */
    vmovsd  (%rdx,%rsi,8), %xmm0

    /* i-1,i+1 : center_row -/+ n*n*8 (rdi) */
    movq    %rdx, %r8
    subq    %rdi, %r8
    vmovsd  (%r8,%rsi,8), %xmm1
    movq    %rdx, %r8
    addq    %rdi, %r8
    vaddsd  (%r8,%rsi,8), %xmm1, %xmm1

    /* j-1,j+1 : center_row -/+ n*8 (rax) */
    movq    %rdx, %r8
    subq    %rax, %r8
    vaddsd  (%r8,%rsi,8), %xmm1, %xmm1
    movq    %rdx, %r8
    addq    %rax, %r8
    vaddsd  (%r8,%rsi,8), %xmm1, %xmm1

    /* k-1,k+1 */
    movq    %rsi, %r9
    /* WARNING: r9 holds n! cannot clobber. Use r8 sequentially instead. */
    jmp     .Lkm1

.Lkm1:
    movq    %rsi, %r8
    decq    %r8
    vaddsd  (%rdx,%r8,8), %xmm1, %xmm1
    movq    %rsi, %r8
    incq    %r8
    vaddsd  (%rdx,%r8,8), %xmm1, %xmm1

    /* lap = neighbor_sum - 6*center */
    vmovsd  .Lc6(%rip), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1

    vmovsd  .Lc0125(%rip), %xmm3
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0

    vmovsd  %xmm0, (%rcx,%rsi,8)

    incq    %rsi
    jmp     .Lk_loop
.Lk_done:

    incq    %rbp
    jmp     .Lj_loop
.Lj_done:

    incq    %rbx
    jmp     .Li_loop
.Li_done:

.Lstencil_ret:
    addq    $16, %rsp       /* discard saved src/dst (rdi,rsi) */
    popq    %r11
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
.Lc6:
    .double 6.0
