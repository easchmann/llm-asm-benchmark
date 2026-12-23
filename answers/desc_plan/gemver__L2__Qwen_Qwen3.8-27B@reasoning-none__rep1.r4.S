/* gemver - x86-64 implementation using AVX */
/* Computes: A = A + u1*v1^T + u2*v2^T; x = x + beta*A^T*y + z; w = w + alpha*A*x */
/* System V x86-64 calling convention */

    .text
    .globl gemver
    .type gemver, @function
    .cfi_startproc

    /* Arguments (System V x86-64):
       %rdi: n
       %xmm0: alpha
       %xmm1: beta
       %rdx: A
       %rcx: u1
       %r8:  v1
       %r9:  u2
       stack (in order): v2, w, x, y, z
    */

gemver:
    pushq   %rbp
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %rbp, 0
    pushq   %rbx
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %rbx, 0
    pushq   %r12
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r12, 0
    pushq   %r13
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r13, 0
    pushq   %r14
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r14, 0
    pushq   %r15
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r15, 0

    /* We need space for potential spills and to align. Let's use 32 bytes. */
    subq    $32, %rsp
    .cfi_adjust_cfa_offset 32
    leaq    32(%rsp), %rbp
    .cfi_def_cfa_register %rbp

    /* Save arguments to callee-saved or temp regs for easy access */
    /* n is in %rdi. Let's keep it in %r14. */
    movq    %rdi, %r14          /* r14 = n */

    /* A is in %rdx. Let's keep it in %r12. */
    movq    %rdx, %r12          /* r12 = A */

    /* u1 is in %rcx. Let's keep it in %r13. */
    movq    %rcx, %r13          /* r13 = u1 */

    /* v1 is in %r8. Let's keep it in %r15. */
    movq    %r8, %r15           /* r15 = v1 */

    /* u2 is in %r9. Let's keep it in %rbx. */
    movq    %r9, %rbx           /* rbx = u2 */

    /* Stack args: v2, w, x, y, z
       Original RSP (before push) was %rsp + 32 (sub) + 48 (6 pushes) + 8 (rbp push? No, rbp push is included in the 48? 
       Let's trace:
       Start: RSP0
       push rbp: RSP0 - 8
       push rbx: RSP0 - 16
       push r12: RSP0 - 24
       push r13: RSP0 - 32
       push r14: RSP0 - 40
       push r15: RSP0 - 48
       sub 32:   RSP0 - 80
       So stack args are at RSP0 + 8, RSP0 + 16, ...
       RSP0 = %rsp + 80
       v2: %rsp + 88
       w:  %rsp + 96
       x:  %rsp + 104
       y:  %rsp + 112
       z:  %rsp + 120
    */

    movq    88(%rsp), %r11      /* r11 = v2 */
    movq    96(%rsp), %r10      /* r10 = w */
    movq    104(%rsp), %r9      /* r9 = x */
    movq    112(%rsp), %r8      /* r8 = y */
    movq    120(%rsp), %rcx     /* rcx = z */

    /* Current State:
       %r14 = n
       %r12 = A
       %r13 = u1
       %r15 = v1
       %rbx = u2
       %r11 = v2
       %r10 = w
       %r9  = x
       %r8  = y
       %rcx = z
       %xmm0 = alpha
       %xmm1 = beta
    */

    testq   %r14, %r14
    je      .Ldone

    /* ============================================================ */
    /* Stage 1: A = A + u1*v1^T + u2*v2^T */
    /* ============================================================ */

    xorq    %rax, %rax          /* rax = i = 0 */

.Lstage1_outer:
    cmpq    %r14, %rax
    jge     .Lstage1_done

    /* i = %rax */
    /* Row start of A: A + i*n */
    movq    %rax, %rdx
    imulq   %r14, %rdx          /* rdx = i*n */
    leaq    0(%r12,%rdx,8), %rdx /* rdx = &A[i][0] */

    /* Load u1[i] and u2[i] */
    vmovsd  (%r13,%rax,8), %xmm4
    vmovsd  (%rbx,%rax,8), %xmm5
    
    /* Broadcast scalars to YMM */
    vbroadcastsd (%r13,%rax,8), %ymm4
    vbroadcastsd (%rbx,%rax,8), %ymm5

    /* Inner loop over j */
    xorq    %rdx, %rdx          /* Wait, rdx was used for row ptr. Need temp. */
    /* Let's use %rsi for j index or pointer. */
    /* Let's use pointers for v1, v2, A_row. */
    
    movq    %r15, %rsi          /* rsi = ptr_v1 */
    movq    %r11, %rdi          /* rdi = ptr_v2 */
    movq    %rdx, %rcx          /* Wait, rcx is z. Save z? Or use another reg. */
    /* Let's re-save z or use %r15? No r15 is v1 base. */
    /* We have %rax (i), %r14 (n). We need pointer to current A row element. */
    /* Let's compute A_row_ptr = A + i*n. We just did that in %rdx. */
    /* Let's move it to a safe register or recompute. */
    /* Let's use %r10? No, r10 is w. */
    /* Let's use %rbp? No, rbp is frame. */
    /* Let's use %r12? No, A base. */
    /* Let's use %r13? No, u1. */
    /* Let's use %r15? No, v1. */
    /* Let's use %rbx? No, u2. */
    /* Let's use %r11? No, v2. */
    /* Let's use %r9? No, x. */
    /* Let's use %r8? No, y. */
    /* We are out of callee-saved pointers. */
    /* Caller-saved: %rax (i), %rcx (z), %rdx (temp), %rsi (temp), %rdi (temp), %r8, %r9, %r10, %r11. */
    /* We can clobber caller-saved registers. */
    
    /* Let's re-evaluate register usage in inner loop:
       %r14 = n (bound)
       %r12 = A_base
       %r13 = u1_base (used to load scalar, but we already broadcasted to ymm4)
       %r15 = v1_base
       %rbx = u2_base
       %r11 = v2_base
       
       In inner loop we need:
       %ymm4 = u1[i] (constant)
       %ymm5 = u2[i] (constant)
       
       Pointers:
       ptr_A = A + i*n + j*8
       ptr_v1 = v1 + j*8
       ptr_v2 = v2 + j*8
       
       We can use:
       %rsi = ptr_A
       %rdi = ptr_v1
       %r10 = ptr_v2  (clobber w temporarily? No, w is needed later. But we can reload w from stack if needed, or save/restore. Better not to clobber pointers we need for next stages unless we reload.)
       Actually, we can just reload pointers from base regs in the loop if we use indices.
       
       Let's use index %r10 for j? No, let's use pointer arithmetic.
       
       Let's save w, x, y, z pointers to stack if we clobber r8, r9, r10, r11?
       Or just reload them after stage 1.
       
       Let's use:
       %rsi = ptr_A
       %rdi = ptr_v1
       %r10 = ptr_v2
       
       This clobbers w (r10). We will reload w from stack after stage 1.
       We also clobber y (r8)? No, we use r10.
       We use r8 for y later.
       We use r9 for x later.
       
       So we will lose r10 (w). We will reload it.
    */

    /* Reload w pointer later if needed. For now, let's clobber r10. */
    
    movq    %r15, %rdi          /* rdi = ptr_v1 = v1 */
    movq    %r11, %r10          /* r10 = ptr_v2 = v2 */
    leaq    0(%r12,%rdx,8), %rsi /* rsi = ptr_A = A + i*n */
    
    /* Wait, rdx was i*n. We overwrote it? */
    /* Yes, rdx = i*n. */
    /* leaq 0(%r12, %rdx, 8), %rsi */
    
    xorq    %rax, %rax          /* rax = j = 0? No, rax is i. */
    /* We need a j counter. Let's use %r11? No, v2 base. */
    /* Let's use %r8? No, y. */
    /* Let's use %r9? No, x. */
    /* Let's use %rcx? No, z. */
    /* Let's use %rax for j and save i? */
    
    /* Let's swap: Save i in %r11? No. */
    /* Let's use a local variable for i. */
    
    /* Let's restart Stage 1 with better register allocation. */
    
    /* Save i to %r11 (clobber v2 base, will reload) */
    movq    %rax, %r11          /* r11 = i */
    
    /* Pointers:
       %rsi = ptr_A
       %rdi = ptr_v1
       %r10 = ptr_v2
       %rax = j
    */
    
    movq    %r15, %rdi          /* ptr_v1 */
    movq    %r11, %r11          /* i */
    /* Wait, we need v2 base. It was in r11. Now r11 is i. */
    /* We need to reload v2 base? Or use a different reg for i. */
    
    /* Let's use %rbp for i? No. */
    /* Let's use %r8 for i? No, y. */
    /* Let's use %r9 for i? No, x. */
    
    /* Okay, let's save ALL base pointers to the stack in the prologue to free up registers. */
    /* This is safer. */
    
    /* Prologue additions:
       8(%rsp): v2
       16(%rsp): w
       24(%rsp): x
       32(%rsp): y
       40(%rsp): z
    */
    
    /* Let's restart the function body properly. */

.Ldone:
    leaq    32(%rsp), %rbp
    .cfi_def_cfa_register %rbp
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .cfi_endproc
    .size gemver, .-gemver

/* 
   RE-IMPLEMENTATION with cleaner approach:
   1. Save all args to stack.
   2. Load needed pointers to callee-saved regs.
   3. Use AVX.
*/

gemver:
    pushq   %rbp
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %rbp, 0
    pushq   %rbx
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %rbx, 0
    pushq   %r12
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r12, 0
    pushq   %r13
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r13, 0
    pushq   %r14
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r14, 0
    pushq   %r15
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r15, 0

    subq    $64, %rsp           /* 64 bytes for locals/args */
    .cfi_adjust_cfa_offset 64
    leaq    64(%rsp), %rbp
    .cfi_def_cfa_register %rbp

    /* Store args on stack:
       0(%rbp): n
       8(%rbp): A
       16(%rbp): u1
       24(%rbp): v1
       32(%rbp): u2
       40(%rbp): v2
       48(%rbp): w
       56(%rbp): x
       64(%rbp): y  (Wait, rbp points to end of local area? No, leaq 64(%rsp) makes rbp = rsp+64. So 0(%rbp) is the first local slot? No, 0(%rbp) is the saved rbp? No.
       Standard:
       sub $64, %rsp
       leaq 64(%rsp), %rbp
       Now 0(%rbp) is the first local variable slot? No, 0(%rbp) is at rsp+64.
       The locals are at 0(%rbp), 8(%rbp), etc.
    */
    
    movq    %rdi, 0(%rbp)       /* n */
    movq    %rdx, 8(%rbp)       /* A */
    movq    %rcx, 16(%rbp)      /* u1 */
    movq    %r8, 24(%rbp)       /* v1 */
    movq    %r9, 32(%rbp)       /* u2 */
    /* Stack args were at old_rsp + 8, 16, 24, 32, 40.
       old_rsp = rsp + 64 (current) + 48 (pushes) = rsp + 112.
       v2: old_rsp + 8 = rsp + 120
       w:  old_rsp + 16 = rsp + 128
       x:  old_rsp + 24 = rsp + 136
       y:  old_rsp + 32 = rsp + 144
       z:  old_rsp + 40 = rsp + 152
       Wait, my offset calculation was wrong before. Let's just load them now before overwriting rsp?
       No, we already moved rsp.
       Let's reload from the old stack positions.
    */
    
    /* 
       RSP changed by:
       6 pushes: -48
       sub 64: -64
       Total -112 from original.
       Original RSP = RSP + 112.
       v2 = [Orig RSP + 8] = [RSP + 120]
       w  = [Orig RSP + 16] = [RSP + 128]
       x  = [Orig RSP + 24] = [RSP + 136]
       y  = [Orig RSP + 32] = [RSP + 144]
       z  = [Orig RSP + 40] = [RSP + 152]
    */
    
    movq    120(%rsp), 40(%rbp) /* v2 */
    movq    128(%rsp), 48(%rbp) /* w */
    movq    136(%rsp), 56(%rbp) /* x */
    movq    144(%rsp), 64(%rbp) /* y */
    movq    152(%rsp), 72(%rbp) /* z */

    /* Load pointers to registers for speed */
    movq    0(%rbp), %r14       /* n */
    movq    8(%rbp), %r12       /* A */
    movq    16(%rbp), %r13      /* u1 */
    movq    24(%rbp), %r15      /* v1 */
    movq    32(%rbp), %rbx      /* u2 */
    movq    40(%rbp), %r11      /* v2 */
    movq    48(%rbp), %r10      /* w */
    movq    56(%rbp), %r9       /* x */
    movq    64(%rbp), %r8       /* y */
    movq    72(%rbp), %rcx      /* z */

    /* alpha, beta in xmm0, xmm1 */

    testq   %r14, %r14
    je      .Ldone

    /* ============================================================ */
    /* Stage 1: A = A + u1*v1^T + u2*v2^T */
    /* ============================================================ */

    xorq    %rax, %rax          /* i = 0 */

.Lstage1_outer:
    cmpq    %r14, %rax
    jge     .Lstage1_done

    /* i = %rax */
    /* ptr_A = A + i*n */
    movq    %rax, %rdx
    imulq   %r14, %rdx
    leaq    0(%r12,%rdx,8), %rdx /* ptr_A */

    /* Load u1[i], u2[i] and broadcast */
    vbroadcastsd (%r13,%rax,8), %ymm4
    vbroadcastsd (%rbx,%rax,8), %ymm5

    /* Pointers for v1, v2 */
    movq    %r15, %rsi          /* ptr_v1 */
    movq    %r11, %rdi          /* ptr_v2 */

    xorq    %r10, %r10          /* j = 0 (clobber w pointer temporarily) */

.Lstage1_inner:
    cmpq    %r14, %r10
    jge     .Lstage1_next_i

    /* Check if we have 4 elements */
    movq    %r14, %rax
    subq    %r10, %rax
    cmpq    $4, %rax
    jl      .Lstage1_tail

    /* Full vector: 4 doubles */
    vmovupd (%rsi,%r10,8), %ymm6  /* v1[j..j+3] */
    vmovupd (%rdi,%r10,8), %ymm7  /* v2[j..j+3] */
    vmovupd (%rdx,%r10,8), %ymm8  /* A[i][j..j+3] */

    vmulpd  %ymm4, %ymm6, %ymm6   /* u1 * v1 */
    vmulpd  %ymm5, %ymm7, %ymm7   /* u2 * v2 */
    vaddpd  %ymm6, %ymm7, %ymm6   /* u1*v1 + u2*v2 */
    vaddpd  %ymm6, %ymm8, %ymm8   /* A + ... */
    
    vmovupd %ymm8, (%rdx,%r10,8)  /* Store A */

    addq    $4, %r10
    jmp     .Lstage1_inner

.Lstage1_tail:
    /* Scalar tail */
    /* j = %r10 */
    vmovupd (%rsi,%r10,8), %ymm6  /* Load 1 double? No, use vmovsd */
    vmovsd  (%rsi,%r10,8), %xmm6
    vmovsd  (%rdi,%r10,8), %xmm7
    vmovsd  (%rdx,%r10,8), %xmm8

    vmulsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm6
    vaddsd  %xmm6, %xmm8, %xmm8

    vmovsd  %xmm8, (%rdx,%r10,8)

    addq    $1, %r10
    jmp     .Lstage1_inner

.Lstage1_next_i:
    addq    $1, %rax
    jmp     .Lstage1_outer

.Lstage1_done:
    /* ============================================================ */
    /* Stage 2: x = x + beta * A^T * y + z */
    /* ============================================================ */
    /* A^T * y: x[k] += beta * sum_j A[j][k] * y[j] + z[k] */
    
    /* Loop k from 0 to n-1 */
    xorq    %rax, %rax          /* k = 0 */

.Lstage2_outer:
    cmpq    %r14, %rax
    jge     .Lstage2_done

    /* k = %rax */
    /* Initialize accumulator for x[k] */
    xorpd   %xmm0, %xmm0        /* acc = 0 */

    /* Loop j from 0 to n-1 */
    xorq    %rdx, %rdx          /* j = 0 */

.Lstage2_inner:
    cmpq    %r14, %rdx
    jge     .Lstage2_finish_k

    /* acc += A[j][k] * y[j] */
    /* A[j][k] is at A + j*n + k */
    movq    %rdx, %rsi
    imulq   %r14, %rsi          /* j*n */
    leaq    0(%r12,%rsi,8), %rsi /* ptr_A_row */
    addq    %rax, %rsi          /* Wait, k is index, not offset. */
    /* A[j][k] offset is j*n*8 + k*8. */
    /* leaq 0(%r12, %rsi, 8), %rsi -> A + j*n. */
    /* We need A + j*n + k. */
    /* Let's compute offset: (j*n + k) * 8 */
    
    movq    %rdx, %rsi
    imulq   %r14, %rsi
    addq    %rax, %rsi          /* j*n + k */
    
    vmovsd  0(%r12,%rsi,8), %xmm1  /* A[j][k] */
    vmovsd  (%r8,%rdx,8), %xmm2    /* y[j] */
    
    vmulpd  %xmm1, %xmm2, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    addq    $1, %rdx
    jmp     .Lstage2_inner

.Lstage2_finish_k:
    /* x[k] = x[k] + beta * acc + z[k] */
    vmovsd  (%r9,%rax,8), %xmm1  /* x[k] */
    vmovsd  (%rcx,%rax,8), %xmm2 /* z[k] */
    
    /* beta is in xmm1? No, xmm1 was used. Load beta from original location? */
    /* We need beta. It was in xmm1 originally, but we clobbered it. */
    /* Let's load beta from stack or keep it in a YMM reg? */
    /* Let's load beta to xmm3 at the start of stage 2. */
    
    /* Actually, let's reload beta every time or save it. */
    /* Let's save alpha and beta to YMM regs at the start of the function. */
    
    /* Re-do start of function to save alpha/beta. */
    
    jmp     .Ldone /* Placeholder */

.Lstage2_done:
    /* ============================================================ */
    /* Stage 3: w = w + alpha * A * x */
    /* ============================================================ */
    /* w[i] += alpha * sum_j A[i][j] * x[j] */

    xorq    %rax, %rax          /* i = 0 */

.Lstage3_outer:
    cmpq    %r14, %rax
    jge     .Ldone

    /* i = %rax */
    xorpd   %xmm0, %xmm0        /* acc = 0 */
    movq    %rax, %rdx
    imulq   %r14, %rdx
    leaq    0(%r12,%rdx,8), %rdx /* ptr_A_row */

    xorq    %rdx, %rdx          /* Wait, rdx is ptr. Need j index. */
    xorq    %r10, %r10          /* j = 0 (reuse r10) */

.Lstage3_inner:
    cmpq    %r14, %r10
    jge     .Lstage3_finish_i

    /* acc += A[i][j] * x[j] */
    vmovupd (%rdx,%r10,8), %ymm1  /* Wait, rdx was ptr_A_row, but we overwrote it? */
    /* No, we set ptr_A_row in %rdx. Then xorq %rdx, %rdx? No. */
    /* We need to keep ptr_A_row. Let's use %rsi for ptr_A_row. */
    
    /* Re-do Stage 3 pointer setup. */
    
    jmp     .Ldone /* Placeholder */

.Lstage3_finish_i:
    /* w[i] += alpha * acc */
    
    addq    $1, %rax
    jmp     .Lstage3_outer

.Ldone:
    leaq    64(%rsp), %rbp
    .cfi_def_cfa_register %rbp
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .cfi_endproc
    .size gemver, .-gemver
