    .text
    .globl mm3
    .type mm3, @function

mm3:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stack args: fake_ret is at rsp+48 on entry to function;
       after 6 pushes (48 bytes), A is at original rsp+8 = current-40+8 = rsp+8.
       Also spilled regs land at rsp+48..rsp+56. Let's spill them there. */
    movq    %rdi, 48(%rsp)          /* ni */
    movq    %rsi, 56(%rsp)          /* nj */
    movq    %rdx, 64(%rsp)          /* nk */
    movq    %rcx, 72(%rsp)          /* nl */
    movq    %r8,  80(%rsp)          /* nm */
    movq    %r9,  88(%rsp)          /* E  */

    /* Re-read rsp-using offsets: stack args currently at current rsp:
       entry: rsp_entry = value before any push.
       After 6 pushes of 8 bytes = 48 bytes: rsp = rsp_entry - 48.
       Stack args were at rsp_entry+8 (A) ... rsp_entry+56 (G).
       So A is at (rsp+48)+8 = rsp+56 (overlaps nj spill). Conflict! */

    /* Use a different spill area: use rsp_entry+0..rsp_entry+47 (padding).
       Access via saved rsp. */

    /* Recover saved_rsp = rsp + 48 */
    leaq    48(%rsp), %rbx          /* rbx = original rsp (points to return addr) */
    movq    8(%rbx),  %r12          /* A arg loaded into r12 as scratch, but lose it?
                                       Actually let's just store args in scratch slots
                                       relative to original rsp. But we must preserve
                                       memory up to rsp_entry+47 for spill (it's whitespace
                                       between retaddr and rsp_entry+48 where A starts).
                                       So we can store our spills there safely. */

    /* Actually rsp_entry+0..rsp_entry+47 is the 6 pushed reg save area,
       i.e., rsp+0..rsp+47 which is saved regs - can't reuse! */

    /* Allocate more stack space for spills. Use additional 64 bytes below rsp. */
    /* Easier: just remember rbx=original rsp. Load stack args directly, but we
       already clobbered rdi, etc. The 6 stack args are still in memory and
       untouched. Let's reload them each use, or stash them in regs we won't
       use yet. Strategy: copy all 12 args into scratch regs / stack below rsp
       before starting the algorithm. */

    /* Original rsp is rbx. Add extra space below rsp for spills. */
    subq    $64, %rsp               /* now rsp points to free 64 bytes (below saved r15) */
    /* But we need to restore properly; recompute original rsp = rsp + 64 + 48 = rsp + 112 */
    leaq    112(%rsp), %rbx         /* rbx = original rsp (ret addr slot) */
    /* Spill 12 args to [rsp..rsp+95], 12 qwords = 96 bytes > 64. Add more. */
    addq    $32, %rsp               /* now 96 bytes free; original rsp = rsp + 96 + 48 */
    leaq    144(%rsp), %rbx

    /* Now rbx = original rsp (ret addr), rsp is free 96 bytes. */
    movq    %rdi,   0(%rsp)         /* ni */
    movq    %rsi,   8(%rsp)         /* nj */
    movq    %rdx,  16(%rsp)         /* nk */
    movq    %rcx,  24(%rsp)         /* nl */
    movq    %r8,   32(%rsp)         /* nm */
    movq    %r9,   40(%rsp)         /* E  */
    movq    8(%rbx),  %rax          /* A */
    movq    %rax,  48(%rsp)
    movq    16(%rbx), %rax          /* B */
    movq    %rax,  56(%rsp)
    movq    24(%rbx), %rax          /* F */
    movq    %rax,  64(%rsp)
    movq    32(%rbx), %rax          /* C */
    movq    %rax,  72(%rsp)
    movq    40(%rbx), %rax          /* D */
    movq    %rax,  80(%rsp)
    movq    48(%rbx), %rax          /* G */
    movq    %rax,  88(%rsp)
    /* Save original rsp to restore properly at end */
    movq    %rbx,  96(%rsp)

/* =====================================================================
 * PHASE 1: E = A * B   (E: ni x nj, A: ni x nk, B: nk x nj)
 * ===================================================================== */
    movq    0(%rsp), %rbx           /* ni */
    movq    8(%rsp), %r9            /* nj */
    movq    16(%rsp), %r8           /* nk */
    testq   %rbx, %rbx
    jle     .Lphase2
    testq   %r9, %r9
    jle     .Lphase2
    testq   %r8, %r8
    jle     .Lphase2               /* nk >= 1 always, but be safe */

    leaq    (,%r9,8), %r13          /* r13 = nj*8 */
    leaq    (,%r8,8), %r10          /* r10 = nk*8 */

    xorq    %r14, %r14              /* i = 0 */

.Lp1_i:
    cmpq    %rbx, %r14
    jge     .Lphase2

    movq    %r14, %rax
    imulq   %r10, %rax
    addq    48(%rsp), %rax          /* rax = &A[i][0]   (row start) */

    movq    %r14, %rdi
    imulq   %r13, %rdi
    addq    40(%rsp), %rdi          /* rdi = &E[i][0]   (row start) */

    xorq    %r11, %r11              /* j = 0 */

.Lp1_j:
    movq    %r9, %r15
    subq    %r11, %r15
    cmpq    $4, %r15
    jl      .Lp1_j_scalar

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rax, %rsi              /* rsi = &A[i][0] */
    leaq    (,%r11,8), %r12
    addq    56(%rsp), %r12          /* &B[0][j] */
    movq    %r8, %rcx

.Lp1_kv:
    vbroadcastsd (%rsi), %ymm1
    vmovupd (%r12), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lp1_kv

    vmovupd %ymm0, (%rdi,%r11,8)
    addq    $4, %r11
    jmp     .Lp1_j

.Lp1_j_scalar:
    testq   %r15, %r15
    jle     .Lp1_i_next

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    56(%rsp), %r12
    movq    %r8, %rcx

.Lp1_ks:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%r12), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lp1_ks

    vmovsd  %xmm0, (%rdi,%r11,8)
    incq    %r11
    jmp     .Lp1_j

.Lp1_i_next:
    incq    %r14
    jmp     .Lp1_i

/* =====================================================================
 * PHASE 2: F = C * D   (F: nj x nl, C: nj x nm, D: nm x nl)
 * ===================================================================== */
.Lphase2:
    movq    8(%rsp), %rbx           /* nj */
    movq    24(%rsp), %r9           /* nl */
    movq    32(%rsp), %r8           /* nm */
    testq   %rbx, %rbx
    jle     .Lphase3
    testq   %r9, %r9
    jle     .Lphase3
    testq   %r8, %r8
    jle     .Lphase3

    leaq    (,%r9,8), %r13
    leaq    (,%r8,8), %r10

    xorq    %r14, %r14

.Lp2_i:
    cmpq    %rbx, %r14
    jge     .Lphase3

    movq    %r14, %rax
    imulq   %r10, %rax
    addq    72(%rsp), %rax          /* &C[i][0] */

    movq    %r14, %rdi
    imulq   %r13, %rdi
    addq    64(%rsp), %rdi          /* &F[i][0] */

    xorq    %r11, %r11

.Lp2_j:
    movq    %r9, %r15
    subq    %r11, %r15
    cmpq    $4, %r15
    jl      .Lp2_j_scalar

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    80(%rsp), %r12          /* &D[0][j] */
    movq    %r8, %rcx

.Lp2_kv:
    vbroadcastsd (%rsi), %ymm1
    vmovupd (%r12), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lp2_kv

    vmovupd %ymm0, (%rdi,%r11,8)
    addq    $4, %r11
    jmp     .Lp2_j

.Lp2_j_scalar:
    testq   %r15, %r15
    jle     .Lp2_i_next

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    80(%rsp), %r12
    movq    %r8, %rcx

.Lp2_ks:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%r12), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lp2_ks

    vmovsd  %xmm0, (%rdi,%r11,8)
    incq    %r11
    jmp     .Lp2_j

.Lp2_i_next:
    incq    %r14
    jmp     .Lp2_i

/* =====================================================================
 * PHASE 3: G = E * F   (G: ni x nl, E: ni x nj, F: nj x nl)
 * ===================================================================== */
.Lphase3:
    movq    0(%rsp), %rbx           /* ni */
    movq    24(%rsp), %r9           /* nl */
    movq    8(%rsp), %r8            /* nj */
    testq   %rbx, %rbx
    jle     .Ldone
    testq   %r9, %r9
    jle     .Ldone
    testq   %r8, %r8
    jle     .Ldone

    leaq    (,%r9,8), %r13
    leaq    (,%r8,8), %r10

    xorq    %r14, %r14

.Lp3_i:
    cmpq    %rbx, %r14
    jge     .Ldone

    movq    %r14, %rax
    imulq   %r10, %rax
    addq    40(%rsp), %rax          /* &E[i][0] */

    movq    %r14, %rdi
    imulq   %r13, %rdi
    addq    88(%rsp), %rdi          /* &G[i][0] */

    xorq    %r11, %r11

.Lp3_j:
    movq    %r9, %r15
    subq    %r11, %r15
    cmpq    $4, %r15
    jl      .Lp3_j_scalar

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    64(%rsp), %r12          /* &F[0][j] */
    movq    %r8, %rcx

.Lp3_kv:
    vbroadcastsd (%rsi), %ymm1
    vmovupd (%r12), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lp3_kv

    vmovupd %ymm0, (%rdi,%r11,8)
    addq    $4, %r11
    jmp     .Lp3_j

.Lp3_j_scalar:
    testq    %r15, %r15
    jle     .Lp3_i_next

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rax, %rsi
    leaq    (,%r11,8), %r12
    addq    64(%rsp), %r12
    movq    %r8, %rcx

.Lp3_ks:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%r12), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    %r13, %r12
    decq    %rcx
    jnz     .Lp3_ks

    vmovsd  %xmm0, (%rdi,%r11,8)
    incq    %r11
    jmp     .Lp3_j

.Lp3_i_next:
    incq    %r14
    jmp     .Lp3_i

.Ldone:
    vzeroupper
    /* Restore rsp to original (144 bytes up) and pop saved regs */
    addq    $144, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
