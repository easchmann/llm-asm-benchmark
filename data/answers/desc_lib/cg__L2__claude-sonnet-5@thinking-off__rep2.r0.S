/* cg.S
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * work layout: r = work + 0*n, p = work + 1*n, Ap = work + 2*n
 * where n = nx*ny*nz.
 *
 * System V AMD64 calling convention.
 * Args: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rsp+8]=work (stack arg 7th)
 */

    .text
    .globl cg
    .type cg,@function

/* We use callee-saved registers to hold persistent values across the whole function:
 * r12 = nx
 * r13 = ny
 * r14 = nz
 * r15 = iters (as counter)
 * rbx = n = nx*ny*nz
 * r8  = b pointer  (preserved from arg)
 * r9  = x pointer
 * r10 = r pointer (work+0)
 * r11 = p pointer (work+n)
 * r12... wait r12 used for nx. Use rbp? can't use rbp as pointer easily but fine.
 *
 * Let's reassign carefully below.
 */

cg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r9           /* save x pointer slot - will reorganize below */
    sub     $8, %rsp       /* align stack (7 pushes so far = odd, plus this sub keeps 16-align) */

    /* Load work pointer from stack (7th integer arg) */
    /* Original stack layout before our pushes: return addr at [rsp0], then work at [rsp0+8] */
    /* We've done: push rbx,rbp,r12,r13,r14,r15,r9 (7 pushes = 56 bytes) then sub 8 => 64 bytes total */
    movq    64+8(%rsp), %rax   /* work = original [rsp+8] now at [rsp+64+8] */

    /* Save args into callee-saved regs */
    movq    %rdi, %r12      /* nx */
    movq    %rsi, %r13      /* ny */
    movq    %rdx, %r14      /* nz */
    movq    %rcx, %r15      /* iters */
    /* r8 = b (already in r8) */
    /* x pointer was in r9, we pushed it; restore below from stack when needed, but keep copy */
    movq    %r9, %rbp       /* x pointer kept in rbp */

    /* n = nx*ny*nz */
    movq    %r12, %rbx
    imulq   %r13, %rbx
    imulq   %r14, %rbx

    /* r pointer = work, p pointer = work+n, Ap pointer = work+2n */
    movq    %rax, %r10      /* r */
    leaq    (%rax, %rbx, 8), %r11   /* p = work + n*8 */
    leaq    (%r11, %rbx, 8), %rdx   /* Ap = work + 2n*8 */
    /* store Ap pointer on stack since we're low on regs; put it just below current rsp */
    movq    %rdx, -8(%rsp)
    /* reserve extra stack space for locals we need: Ap ptr already stored, also b,x pointers */
    sub     $64, %rsp
    movq    %rdx, 0(%rsp)   /* Ap */
    movq    %r8,  8(%rsp)   /* b */
    movq    %rbp, 16(%rsp)  /* x */
    movq    %r10, 24(%rsp)  /* r */
    movq    %r11, 32(%rsp)  /* p */
    movq    %rbx, 40(%rsp)  /* n */
    movq    %r12, 48(%rsp)  /* nx */
    movq    %r13, 56(%rsp)  /* ny */
    /* nz still in r14, iters in r15 */

    /* ----- Step 1: compute Ax, then r = b - Ax, p = r ----- */
    /* We'll implement a routine inline: compute A*v into dest, given v pointer */
    /* Compute Ap_tmp = A*x -> store into Ap buffer (use as scratch), then r = b - Ap_tmp, p = r */

    movq    16(%rsp), %rdi  /* x */
    movq    0(%rsp), %rsi   /* dest = Ap buffer */
    call    apply_A

    /* r = b - Ap; p = r */
    movq    40(%rsp), %rcx  /* n */
    movq    8(%rsp), %rsi   /* b */
    movq    0(%rsp), %rdx   /* Ap (=A*x) */
    movq    24(%rsp), %rdi  /* r */
    movq    32(%rsp), %r8   /* p */
    xorq    %rax, %rax
.init_rp_loop:
    cmpq    %rcx, %rax
    jge     .init_rp_done
    movsd   (%rsi, %rax, 8), %xmm0
    movsd   (%rdx, %rax, 8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi, %rax, 8)
    movsd   %xmm0, (%r8, %rax, 8)
    incq    %rax
    jmp     .init_rp_loop
.init_rp_done:

    /* rr = r^T r (initial) */
    movq    24(%rsp), %rdi
    movq    40(%rsp), %rcx
    call    dotprod
    movsd   %xmm0, 64(%rsp)   /* rr_old */

    /* main loop */
    xorq    %r9, %r9          /* iteration counter */
.main_loop:
    cmpq    %r15, %r9
    jge     .main_done

    /* Ap = A*p */
    movq    32(%rsp), %rdi
    movq    0(%rsp), %rsi
    call    apply_A

    /* pAp = p^T Ap */
    movq    32(%rsp), %rdi
    movq    0(%rsp), %rsi
    movq    40(%rsp), %rcx
    call    dotprod2
    movsd   %xmm0, 72(%rsp)   /* pAp */

    /* alpha = rr_old / pAp */
    movsd   64(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 80(%rsp)  /* alpha */

    /* x += alpha*p ; r -= alpha*Ap */
    movq    40(%rsp), %rcx
    movq    16(%rsp), %rdi   /* x */
    movq    32(%rsp), %rsi   /* p */
    movq    24(%rsp), %rdx   /* r */
    movq    0(%rsp), %r8     /* Ap */
    movsd   80(%rsp), %xmm0  /* alpha broadcast */
    vbroadcastsd %xmm0, %ymm0
    xorq    %rax, %rax
    movq    %rcx, %r10
    andq    $-4, %r10
.upd_loop_v:
    cmpq    %r10, %rax
    jge     .upd_loop_tail_start
    vmovupd (%rdi, %rax, 8), %ymm1
    vmovupd (%rsi, %rax, 8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1    /* ymm1 = x + alpha*p */
    vmovupd %ymm1, (%rdi, %rax, 8)
    vmovupd (%rdx, %rax, 8), %ymm3
    vmovupd (%r8, %rax, 8), %ymm4
    vfnmadd231pd %ymm0, %ymm4, %ymm3   /* ymm3 = r - alpha*Ap */
    vmovupd %ymm3, (%rdx, %rax, 8)
    addq    $4, %rax
    jmp     .upd_loop_v
.upd_loop_tail_start:
    movq    80(%rsp), %rax     /* reuse? no, need scalar alpha; reload */
.upd_tail:
    movq    40(%rsp), %rcx
    movq    %rax, %r11
.upd_tail_recompute:
    /* recompute rax index properly: start from r10 (vector end) */
.upd_scalar_setup:
    movq    %r10, %rax
.upd_scalar_loop:
    cmpq    %rcx, %rax
    jge     .upd_scalar_done
    movsd   (%rdi, %rax, 8), %xmm1
    movsd   (%rsi, %rax, 8), %xmm2
    movsd   80(%rsp), %xmm0
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdi, %rax, 8)
    movsd   (%rdx, %rax, 8), %xmm3
    movsd   (%r8, %rax, 8), %xmm4
    movsd   80(%rsp), %xmm0
    mulsd   %xmm0, %xmm4
    subsd   %xmm4, %xmm3
    movsd   %xmm3, (%rdx, %rax, 8)
    incq    %rax
    jmp     .upd_scalar_loop
.upd_scalar_done:

    /* rr_new = r^T r */
    movq    24(%rsp), %rdi
    movq    40(%rsp), %rcx
    call    dotprod
    movsd   %xmm0, 88(%rsp)  /* rr_new */

    /* beta = rr_new / rr_old */
    movsd   88(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 96(%rsp)  /* beta */

    /* p = r + beta*p */
    movq    40(%rsp), %rcx
    movq    24(%rsp), %rdi
    movq    32(%rsp), %rsi
    movsd   96(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0
    xorq    %rax, %rax
    movq    %rcx, %r10
    andq    $-4, %r10
.p_upd_v:
    cmpq    %r10, %rax
    jge     .p_upd_tail
    vmovupd (%rdi, %rax, 8), %ymm1
    vmovupd (%rsi, %rax, 8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%rsi, %rax, 8)
    addq    $4, %rax
    jmp     .p_upd_v
.p_upd_tail:
    movq    %r10, %rax
.p_upd_s:
    cmpq    %rcx, %rax
    jge     .p_upd_done
    movsd   (%rdi, %rax, 8), %xmm1
    movsd   (%rsi, %rax, 8), %xmm2
    movsd   96(%rsp), %xmm0
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rsi, %rax, 8)
    incq    %rax
    jmp     .p_upd_s
.p_upd_done:

    /* rr_old = rr_new */
    movsd   88(%rsp), %xmm0
    movsd   %xmm0, 64(%rsp)

    incq    %r9
    jmp     .main_loop

.main_done:
    movsd   64(%rsp), %xmm0   /* return rr_old (= r_iters^T r_iters) */

    add     $104, %rsp
    add     $8, %rsp
    pop     %r9
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size cg, .-cg

/* ---------------------------------------------------------------
 * apply_A: dest[idx] = A * v  (7-point Laplacian with zero Dirichlet bc)
 * in: rdi = v pointer, rsi = dest pointer
 * uses: nx=48(%rsp)? -- NOTE: called with cg's stack frame active (after sub 64).
 * At call sites, rsp is the same as when 0(%rsp).. 56(%rsp) locals are valid,
 * since 'call' pushes return addr but callee doesn't touch rsp before reading;
 * we must account for the pushed return address offset of 8.
 * --------------------------------------------------------------- */
    .type apply_A,@function
apply_A:
    /* adjust: locals are at [rsp+8 .. ] now because of pushed return addr */
    movq    48+8(%rsp), %r8    /* nx */
    movq    56+8(%rsp), %r9    /* ny */
    movq    40+8(%rsp), %rax  /* n (not directly needed but ok) */
    /* we need nz too; it's kept in r14 across the whole cg function (callee-saved, untouched) */
    movq    %r14, %r10         /* nz */

    /* loop over i,j,k using nested loops with linear index t = (i*ny+j)*nz+k */
    xorq    %rax, %rax        /* t = linear index */
    xorq    %r11, %r11        /* i */
.aA_i:
    cmpq    %r8, %r11
    jge     .aA_done
    xorq    %rbx, %rbx        /* j */
.aA_j:
    cmpq    %r9, %rbx
    jge     .aA_i_next
    xorq    %rcx, %rcx        /* k */
.aA_k:
    cmpq    %r10, %rcx
    jge     .aA_j_next

    /* center */
    movsd   (%rdi, %rax, 8), %xmm0
    movsd   .Lsix(%rip), %xmm1
    mulsd   %xmm1, %xmm0       /* 6*center */

    /* i-1 */
    testq   %r11, %r11
    jz      .aA_skip_im1
    movq    %r9, %rdx
    imulq   %r10, %rdx         /* ny*nz */
    movq    %rax, %r12
    subq    %rdx, %r12
    movsd   (%rdi, %r12, 8), %xmm2
    subsd   %xmm2, %xmm0
.aA_skip_im1:
    /* i+1 */
    movq    %r11, %r12
    incq    %r12
    cmpq    %r8, %r12
    jge     .aA_skip_ip1
    movq    %r9, %rdx
    imulq   %r10, %rdx
    movq    %rax, %r12
    addq    %rdx, %r12
    movsd   (%rdi, %r12, 8), %xmm2
    subsd   %xmm2, %xmm0
.aA_skip_ip1:
    /* j-1 */
    testq   %rbx, %rbx
    jz      .aA_skip_jm1
    movq    %rax, %r12
    subq    %r10, %r12
    movsd   (%rdi, %r12, 8), %xmm2
    subsd   %xmm2, %xmm0
.aA_skip_jm1:
    /* j+1 */
    movq    %rbx, %r12
    incq    %r12
    cmpq    %r9, %r12
    jge     .aA_skip_jp1
    movq    %rax, %r12
    addq    %r10, %r12
    movsd   (%rdi, %r12, 8), %xmm2
    subsd   %xmm2, %xmm0
.aA_skip_jp1:
    /* k-1 */
    testq   %rcx, %rcx
    jz      .aA_skip_km1
    movq    %rax, %r12
    decq    %r12
    movsd   (%rdi, %r12, 8), %xmm2
    subsd   %xmm2, %xmm0
.aA_skip_km1:
    /* k+1 */
    movq    %rcx, %r12
    incq    %r12
    cmpq    %r10, %r12
    jge     .aA_skip_kp1
    movq    %rax, %r12
    incq    %r12
    movsd   (%rdi, %r12, 8), %xmm2
    subsd   %xmm2, %xmm0
.aA_skip_kp1:

    movsd   %xmm0, (%rsi, %rax, 8)

    incq    %rax
    incq    %rcx
    jmp     .aA_k
.aA_j_next:
    incq    %rbx
    jmp     .aA_j
.aA_i_next:
    incq    %r11
    jmp     .aA_i
.aA_done:
    ret
    .size apply_A, .-apply_A

/* ---------------------------------------------------------------
 * dotprod: compute dot(v,v) for vector at rdi, length rcx -> xmm0
 * (used for r^T r)
 * --------------------------------------------------------------- */
    .type dotprod,@function
dotprod:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    %rcx, %r8
    andq    $-4, %r8
.dp_v:
    cmpq    %r8, %rax
    jge     .dp_tail
    vmovupd (%rdi, %rax, 8), %ymm1
    vfmadd231pd %ymm1, %ymm1, %ymm0
    addq    $4, %rax
    jmp     .dp_v
.dp_tail:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.dp_s:
    cmpq    %rcx, %rax
    jge     .dp_done
    movsd   (%rdi, %rax, 8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .dp_s
.dp_done:
    ret
    .size dotprod, .-dotprod

/* ---------------------------------------------------------------
 * dotprod2: compute dot(a,b): a at rdi, b at rsi, length rcx -> xmm0
 * --------------------------------------------------------------- */
    .type dotprod2,@function
dotprod2:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    %rcx, %r8
    andq    $-4, %r8
.dp2_v:
    cmpq    %r8, %rax
    jge     .dp2_tail
    vmovupd (%rdi, %rax, 8), %ymm1
    vmovupd (%rsi, %rax, 8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rax
    jmp     .dp2_v
.dp2_tail:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.dp2_s:
    cmpq    %rcx, %rax
    jge     .dp2_done
    movsd   (%rdi, %rax, 8), %xmm1
    movsd   (%rsi, %rax, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .dp2_s
.dp2_done:
    ret
    .size dotprod2, .-dotprod2

    .section .rodata
    .align 8
.Lsix:
    .double 6.0
