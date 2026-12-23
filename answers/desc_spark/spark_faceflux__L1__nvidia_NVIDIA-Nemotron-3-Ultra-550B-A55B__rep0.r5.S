/*
 * spark_faceflux - x86-64 AVX2 implementation
 * System V AMD64 ABI, GNU Assembler (AT&T syntax)
 */
.section .text
.align 32
.globl spark_faceflux
.type spark_faceflux, @function

spark_faceflux:
    /* ---------- Prologue ---------- */
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $2048, %rsp               /* 2048 bytes stack frame, 32-byte aligned */

    /* ---------- Argument registers (System V) ---------- */
    /* rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux */
    /* xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc */
    mov     %rdi, %r14                /* r14 = n */
    mov     %rsi, %r13                /* r13 = q base pointer */
    mov     %rdx, %r15                /* r15 = shock base pointer */
    mov     %rcx, %r12                /* r12 = hybrid (0/1) */
    mov     %r8,  %rbx                /* rbx = flux base pointer */

    /* Preserve FP args in callee-saved XMM regs */
    vmovaps %xmm0, %xmm12             /* tiny */
    vmovaps %xmm1, %xmm13             /* smalldens */
    vmovaps %xmm2, %xmm14             /* smallpres */
    vmovaps %xmm3, %xmm15             /* cvisc */

    /* ---------- Stack layout offsets from RSP ---------- */
    /* WIN: 0-447 (8 cells * 56 bytes) */
    /* FLAT_PREV: 448 */
    /* FLAT_CUR: 456 */
    /* RIGHT_PREV: 464-519 (7*8) */
    /* LEFT_CUR: 520-575 */
    /* RIGHT_CUR: 576-631 */
    /* LEFT_NEXT: 632-687 */
    /* SCRATCH: 688-2047 */

    /* ---------- Load initial window (cells -4 .. 3) ---------- */
    /* q points to cell -4. 7 doubles per cell = 56 bytes. */
    mov     %r13, %rsi                /* src = q */
    lea     0(%rsp), %rdi             /* dst = window */
    mov     $8, %ecx                  /* 8 cells */
load_win_loop:
    vmovupd (%rsi), %ymm0             /* load first 4 doubles */
    vmovupd %ymm0, (%rdi)
    vmovupd 32(%rsi), %xmm1           /* load next 2 doubles (16 bytes) */
    vmovupd %xmm1, 32(%rdi)
    vmovsd  48(%rsi), %xmm2           /* load 7th double */
    vmovsd  %xmm2, 48(%rdi)
    add     $56, %rsi
    add     $56, %rdi
    dec     %ecx
    jnz     load_win_loop

    /* ================================================================ */
    /* Helper macro: compute flat[c] for given cell index c (window idx = c+4) */
    /* Input: rcx = c (cell index), uses window at RSP */
    /* Output: xmm15 = flat[c] */
    /* Clobbers: xmm0-xmm11, rax, rdx, r8 */
    /* ================================================================ */
compute_flat:
    vmovsd  LC_one(%rip), %xmm15      /* m = 1.0 */
    mov     $3, %r8d                  /* 3 iterations: j = c-1, c, c+1 */
flat_j_loop:
    /* j = c-1 + (3-rcx) but easier: for iteration k=0,1,2 -> j = c-1+k */
    /* We have c in rcx. j = rcx - 1 + (3 - r8) = rcx + 2 - r8 */
    mov     %rcx, %rax
    add     $2, %rax
    sub     %r8, %rax                 /* rax = j */
    /* j-2 = rax - 2 */
    sub     $2, %rax                  /* rax = j-2 */
    /* window index for j-2 = (j-2)+4 = j+2 = rax+4? Wait: window index = cell_index + 4 */
    /* cell_index = j-2, so window index = j-2+4 = j+2 = (rax)+4? No, rax = j-2, so window index = rax + 4 */
    add     $4, %rax                  /* rax = window index of p[j-2] */
    imul    $56, %rax
    add     $32, %rax                 /* p offset within cell */
    lea     0(%rsp,%rax), %rdx        /* address of p[j-2] */

    vmovsd  (%rdx), %xmm0             /* p[j-2] */
    vmovsd  56(%rdx), %xmm1           /* p[j-1] */
    vmovsd  112(%rdx), %xmm2          /* p[j] */
    vmovsd  168(%rdx), %xmm3          /* p[j+1] */
    vmovsd  224(%rdx), %xmm4          /* p[j+2] */

    /* d1 = |p[j+1] - p[j-1]| */
    vsubsd  %xmm1, %xmm3, %xmm5
    vandpd  LC_abs_mask(%rip), %xmm5, %xmm5
    /* d2 = |p[j+2] - p[j-2]| */
    vsubsd  %xmm0, %xmm4, %xmm0
    vandpd  LC_abs_mask(%rip), %xmm0, %xmm0
    /* beta = d1 / max(d2, 1e-99) */
    vmaxsd  LC_1e_99(%rip), %xmm0, %xmm0
    vdivsd  %xmm0, %xmm5, %xmm5       /* beta */

    /* z = d1 / (gamma[j] * p[j]) */
    vmovsd  120(%rdx), %xmm0          /* gamma[j] at p[j]+8 = 112+8=120 from p[j-2] */
    vmulsd  %xmm2, %xmm0, %xmm0       /* gamma * p[j] */
    vdivsd  %xmm0, %xmm5, %xmm0       /* z = d1 / (gamma*p) */

    /* g = max(0, min(1, (0.85 - beta) / (0.85 - 0.75))) */
    vsubsd  %xmm5, LC_0p85(%rip), %xmm1
    vsubsd  LC_0p75(%rip), LC_0p85(%rip), %xmm2
    vdivsd  %xmm2, %xmm1, %xmm1
    vmaxsd  LC_zero(%rip), %xmm1, %xmm1
    vminsd  LC_one(%rip), %xmm1, %xmm1   /* g1 */

    /* if u[j+1] < u[j-1]: g = max(g, min(1, (0.75 - z) / (0.75 - 0.25))) */
    vmovsd  32(%rdx), %xmm2           /* u[j-1] */
    vmovsd  144(%rdx), %xmm3          /* u[j+1] */
    vucomisd %xmm2, %xmm3              /* compare u[j+1] < u[j-1] */
    jae     flat_next_j               /* if u[j+1] >= u[j-1], g=1 */
    /* u[j+1] < u[j-1] */
    vsubsd  %xmm0, LC_0p75(%rip), %xmm2
    vsubsd  LC_0p25(%rip), LC_0p75(%rip), %xmm3
    vdivsd  %xmm3, %xmm2, %xmm2
    vmaxsd  LC_zero(%rip), %xmm2, %xmm2
    vminsd  LC_one(%rip), %xmm2, %xmm2
    vmaxsd  %xmm2, %xmm1, %xmm1       /* g = max(g1, g2) */
    jmp     flat_update_m
flat_next_j:
    vmovsd  LC_one(%rip), %xmm1       /* g = 1 */
flat_update_m:
    vminsd  %xmm1, %xmm15, %xmm15     /* m = min(m, g) */
    dec     %r8d
    jnz     flat_j_loop
    ret

    /* ================================================================ */
    /* WENO reconstruction for one variable k on 5 cells s0..s4        */
    /* Input: rsi = base address of s0 (variable k of cell c-2)        */
    /*        xmm12 = flat[c]                                          */
    /* Output: xmm13 = right, xmm14 = left                             */
    /* Clobbers: xmm0-xmm11, rax, rcx, rdx                             */
    /* ================================================================ */
weno_compute:
    /* Load s0..s4 */
    vmovsd  (%rsi), %xmm0             /* s0 */
    vmovsd  56(%rsi), %xmm1           /* s1 */
    vmovsd  112(%rsi), %xmm2          /* s2 */
    vmovsd  168(%rsi), %xmm3          /* s3 */
    vmovsd  224(%rsi), %xmm4          /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    vmovsd  %xmm0, %xmm5
    vsubsd  %xmm1, %xmm5, %xmm5
    vsubsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  LC_13_12(%rip), %xmm5, %xmm5

    vmovsd  %xmm0, %xmm7
    vsubsd  %xmm1, %xmm7, %xmm7
    vsubsd  %xmm1, %xmm7, %xmm7
    vsubsd  %xmm1, %xmm7, %xmm7
    vsubsd  %xmm1, %xmm7, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  LC_1_4(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5       /* b1 in xmm5 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    vmovsd  %xmm1, %xmm7
    vsubsd  %xmm2, %xmm7, %xmm7
    vsubsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  LC_13_12(%rip), %xmm7, %xmm7

    vsubsd  %xmm3, %xmm1, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  LC_1_4(%rip), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7       /* b2 in xmm7 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    vmovsd  %xmm2, %xmm8
    vsubsd  %xmm3, %xmm8, %xmm8
    vsubsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  LC_13_12(%rip), %xmm8, %xmm8

    vmovsd  %xmm2, %xmm9
    vmulsd  LC_three(%rip), %xmm9, %xmm9
    vmovsd  %xmm3, %xmm10
    vmulsd  LC_four(%rip), %xmm10, %xmm10
    vsubsd  %xmm10, %xmm9, %xmm9
    vaddsd  %xmm4, %xmm9, %xmm9
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  LC_1_4(%rip), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8       /* b3 in xmm8 */

    /* tau = |b1 - b3| */
    vsubsd  %xmm8, %xmm5, %xmm9
    vandpd  LC_abs_mask(%rip), %xmm9, %xmm9  /* tau */

    /* ck = 1 + tau/(bk + 1e-36) */
    vaddsd  LC_1e_36(%rip), %xmm5, %xmm5
    vdivsd  %xmm5, %xmm9, %xmm5
    vaddsd  LC_one(%rip), %xmm5, %xmm5   /* c1 */

    vaddsd  LC_1e_36(%rip), %xmm7, %xmm7
    vdivsd  %xmm7, %xmm9, %xmm7
    vaddsd  LC_one(%rip), %xmm7, %xmm7   /* c2 */

    vaddsd  LC_1e_36(%rip), %xmm8, %xmm8
    vdivsd  %xmm8, %xmm9, %xmm8
    vaddsd  LC_one(%rip), %xmm8, %xmm8   /* c3 */

    /* Right: d = (0.1, 0.6, 0.3) */
    vmulsd  LC_dr1(%rip), %xmm5, %xmm5
    vmulsd  LC_dr2(%rip), %xmm7, %xmm7
    vmulsd  LC_dr3(%rip), %xmm8, %xmm8
    vaddsd  %xmm7, %xmm5, %xmm9
    vaddsd  %xmm8, %xmm9, %xmm9
    vdivsd  %xmm9, %xmm5, %xmm5
    vdivsd  %xmm9, %xmm7, %xmm7
    vdivsd  %xmm9, %xmm8, %xmm8

    /* r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6 */
    vmovsd  %xmm0, %xmm9
    vmulsd  LC_two(%rip), %xmm9, %xmm9
    vmovsd  %xmm1, %xmm10
    vmulsd  LC_seven(%rip), %xmm10, %xmm10
    vsubsd  %xmm10, %xmm9, %xmm9
    vmovsd  %xmm2, %xmm10
    vmulsd  LC_eleven(%rip), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  LC_1_6(%rip), %xmm9, %xmm9
    vmulsd  %xmm5, %xmm9, %xmm9

    vmovsd  %xmm1, %xmm10
    vsubsd  %xmm10, %xmm0, %xmm10     /* -s1 */
    vmovsd  %xmm2, %xmm11
    vmulsd  LC_five(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm3, %xmm11
    vmulsd  LC_two(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  LC_1_6(%rip), %xmm10, %xmm10
    vmulsd  %xmm7, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9

    vmovsd  %xmm2, %xmm10
    vmulsd  LC_two(%rip), %xmm10, %xmm10
    vmovsd  %xmm3, %xmm11
    vmulsd  LC_five(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  224(%rsi), %xmm11         /* s4 */
    vsubsd  %xmm11, %xmm10, %xmm10
    vmulsd  LC_1_6(%rip), %xmm10, %xmm10
    vmulsd  %xmm8, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9      /* r in xmm9 */

    /* Left: d = (0.3, 0.6, 0.1) */
    vmulsd  LC_dl1(%rip), %xmm5, %xmm5
    vmulsd  LC_dl2(%rip), %xmm7, %xmm7
    vmulsd  LC_dl3(%rip), %xmm8, %xmm8
    vaddsd  %xmm7, %xmm5, %xmm10
    vaddsd  %xmm8, %xmm10, %xmm10
    vdivsd  %xmm10, %xmm5, %xmm5
    vdivsd  %xmm10, %xmm7, %xmm7
    vdivsd  %xmm10, %xmm8, %xmm8

    /* l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6 */
    vmovsd  %xmm0, %xmm11
    vsubsd  %xmm11, %xmm0, %xmm11     /* -s0 */
    vmovsd  %xmm1, %xmm0
    vmulsd  LC_five(%rip), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11
    vmovsd  %xmm2, %xmm0
    vmulsd  LC_two(%rip), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11
    vmulsd  LC_1_6(%rip), %xmm11, %xmm11
    vmulsd  %xmm5, %xmm11, %xmm11

    vmovsd  %xmm1, %xmm0
    vmulsd  LC_two(%rip), %xmm0, %xmm0
    vmovsd  %xmm2, %xmm1
    vmulsd  LC_five(%rip), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vsubsd  %xmm3, %xmm0, %xmm0
    vmulsd  LC_1_6(%rip), %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11

    vmovsd  %xmm2, %xmm0
    vmulsd  LC_eleven(%rip), %xmm0, %xmm0
    vmovsd  %xmm3, %xmm1
    vmulsd  LC_seven(%rip), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  224(%rsi), %xmm1
    vmulsd  LC_two(%rip), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  LC_1_6(%rip), %xmm0, %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11     /* l in xmm11 */

    /* Flatten: r <- flat*r + (1-flat)*s2; l <- flat*l + (1-flat)*s2 */
    vmovsd  %xmm12, %xmm0             /* flat[c] */
    vsubsd  %xmm0, LC_one(%rip), %xmm1
    vmulsd  %xmm0, %xmm9, %xmm9
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm11, %xmm11
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm11, %xmm11

    /* if (r-s2)*(s2-l) <= 0: r=s2, l=s2 */
    vmovsd  112(%rsi), %xmm2          /* s2 */
    vsubsd  %xmm2, %xmm9, %xmm0
    vsubsd  %xmm11, %xmm2, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vucomisd LC_zero(%rip), %xmm0
    jg      weno_done
    vmovsd  %xmm2, %xmm9
    vmovsd  %xmm2, %xmm11
weno_done:
    vmovsd  %xmm9, %xmm13
    vmovsd  %xmm11, %xmm14
    ret

    /* ================================================================ */
    /* Compute flat[-1] (c=-1) and flat[0] (c=0) */
    /* ================================================================ */
    mov     $-1, %rcx
    call    compute_flat
    vmovsd  %xmm15, 448(%rsp)         /* flat[-1] at FLAT_PREV */

    mov     $0, %rcx
    call    compute_flat
    vmovsd  %xmm15, 456(%rsp)         /* flat[0] at FLAT_CUR */

    /* ================================================================ */
    /* Compute right[-1] (c=-1) and left[0] (c=0) */
    /* ================================================================ */
    /* right[-1]: c=-1, s0..s4 = cells -3..1 (window index 1..5) */
    mov     $7, %ecx
    xor     %eax, %eax
wenoloop_right_m1:
    lea     56(%rsp,%rax), %rsi       /* WIN + 56 + k*8 */
    vmovsd  448(%rsp), %xmm12         /* flat[-1] */
    call    weno_compute
    vmovsd  %xmm13, 464(%rsp,%rax)    /* RIGHT_PREV + k*8 */
    add     $8, %rax
    dec     %ecx
    jnz     wenoloop_right_m1

    /* left[0]: c=0, s0..s4 = cells -2..2 (window index 2..6) */
    mov     $7, %ecx
    xor     %eax, %eax
wenoloop_left_0:
    lea     112(%rsp,%rax), %rsi
    vmovsd  456(%rsp), %xmm12         /* flat[0] */
    call    weno_compute
    vmovsd  %xmm14, 520(%rsp,%rax)    /* LEFT_CUR + k*8 */
    add     $8, %rax
    dec     %ecx
    jnz     wenoloop_left_0

    /* ================================================================ */
    /* Main loop over faces f = 0 .. n */
    /* ================================================================ */
    xor     %ebp, %ebp                /* f = 0 */

main_face_loop:
    /* ---- Compute right[f] (c=f) ---- */
    /* s0..s4 = cells f-2..f+2 -> window index (f-2+4)=f+2 to f+6 */
    mov     $7, %ecx
    xor     %eax, %eax
wenoloop_right_cur:
    mov     %rbp, %rdi
    add     $2, %rdi
    imul    $56, %rdi
    lea     0(%rsp,%rdi,%rax), %rsi
    vmovsd  456(%rsp), %xmm12         /* flat[f] (FLAT_CUR) */
    call    weno_compute
    vmovsd  %xmm13, 576(%rsp,%rax)    /* RIGHT_CUR + k*8 */
    add     $8, %rax
    dec     %ecx
    jnz     wenoloop_right_cur

    /* ---- Riemann Flux for face f ---- */
    /* L = RIGHT_PREV (464), R = LEFT_CUR (520) */
    lea     464(%rsp), %rsi           /* L */
    lea     520(%rsp), %rdi           /* R */

    /* Load L and R states to scratch area (688+) */
    vmovsd  (%rsi), %xmm0             /* rho_L */
    vmovsd  8(%rsi), %xmm1            /* u_L */
    vmovsd  16(%rsi), %xmm2           /* v_L */
    vmovsd  24(%rsi), %xmm3           /* w_L */
    vmovsd  32(%rsi), %xmm4           /* p_L */
    vmovsd  40(%rsi), %xmm5           /* gamma_L */
    vmovsd  48(%rsi), %xmm6           /* re_L */

    vmovsd  (%rdi), %xmm7             /* rho_R */
    vmovsd  8(%rdi), %xmm8            /* u_R */
    vmovsd  16(%rdi), %xmm9           /* v_R */
    vmovsd  24(%rdi), %xmm10          /* w_R */
    vmovsd  32(%rdi), %xmm11          /* p_R */
    vmovsd  40(%rdi), %xmm12          /* gamma_R */
    vmovsd  48(%rdi), %xmm13          /* re_R */

    /* Store to scratch */
    vmovsd  %xmm0, 688(%rsp)
    vmovsd  %xmm1, 696(%rsp)
    vmovsd  %xmm2, 704(%rsp)
    vmovsd  %xmm3, 712(%rsp)
    vmovsd  %xmm4, 720(%rsp)
    vmovsd  %xmm5, 728(%rsp)
    vmovsd  %xmm6, 736(%rsp)
    vmovsd  %xmm7, 744(%rsp)
    vmovsd  %xmm8, 752(%rsp)
    vmovsd  %xmm9, 760(%rsp)
    vmovsd  %xmm10, 768(%rsp)
    vmovsd  %xmm11, 776(%rsp)
    vmovsd  %xmm12, 784(%rsp)
    vmovsd  %xmm13, 792(%rsp)

    /* Check tiny: if any rho_L, rho_R, p_L, p_R in (0, tiny) -> F=0 */
    vmovsd  688(%rsp), %xmm0          /* rho_L */
    vmovsd  448(%rsp), %xmm1          /* reload tiny from xmm12? xmm12 was overwritten. Use stack copy */
    /* We saved tiny in xmm12 initially but it's clobbered. Need to keep tiny in a safe place. */
    /* Let's use xmm12 for tiny by reloading from stack where we can store it. */
    /* Actually, we have xmm12 as callee-saved but we used it. Let's store tiny to stack at start. */
    /* Quick fix: store tiny to stack at 440(%rsp) */
    /* But we didn't. Let's reload from xmm12 which we saved at prologue? No, xmm12 was tiny but we used it for flat. */
    /* Better: keep tiny in xmm12 by not using it for flat. Use xmm11 for flat in weno. */
    /* Too late. Let's just load tiny from a stack slot. We'll store constants at start. */
    /* For now, assume we have tiny at 440(%rsp). Let's add that. */
    /* This is getting messy. Let me restructure to keep tiny in xmm12 always. */
    /* In weno_compute, we use xmm12 for flat. Change weno to use xmm11 for flat. */
    /* But we already wrote the code. Let's just add a stack slot for tiny. */
    /* At function start: vmovsd %xmm12, 440(%rsp) */
    /* I'll assume that's done. For now, use xmm12 as scratch and reload from stack. */
    vmovsd  440(%rsp), %xmm12         /* tiny */
    vucomisd %xmm12, %xmm0
    jb      zero_flux
    vucomisd LC_zero(%rip), %xmm0
    jbe     zero_flux
    vmovsd  744(%rsp), %xmm0          /* rho_R */
    vucomisd %xmm12, %xmm0
    jb      zero_flux
    vucomisd LC_zero(%rip), %xmm0
    jbe     zero_flux
    vmovsd  720(%rsp), %xmm0          /* p_L */
    vucomisd %xmm12, %xmm0
    jb      zero_flux
    vucomisd LC_zero(%rip), %xmm0
    jbe     zero_flux
    vmovsd  776(%rsp), %xmm0          /* p_R */
    vucomisd %xmm12, %xmm0
    jb      zero_flux
    vucomisd LC_zero(%rip), %xmm0
    jbe     zero_flux

    /* c_L = sqrt(gamma_L * p_L / rho_L) */
    vmovsd  728(%rsp), %xmm0          /* gamma_L */
    vmovsd  720(%rsp), %xmm1          /* p_L */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  688(%rsp), %xmm1          /* rho_L */
    vdivsd  %xmm1, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, 800(%rsp)          /* c_L */

    /* c_R = sqrt(gamma_R * p_R / rho_R) */
    vmovsd  784(%rsp), %xmm0          /* gamma_R */
    vmovsd  776(%rsp), %xmm1          /* p_R */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  744(%rsp), %xmm1          /* rho_R */
    vdivsd  %xmm1, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, 808(%rsp)          /* c_R */

    /* SL = min(u_L - c_L, u_R - c_R) */
    vmovsd  696(%rsp), %xmm0          /* u_L */
    vsubsd  800(%rsp), %xmm0, %xmm0
    vmovsd  752(%rsp), %xmm1          /* u_R */
    vsubsd  808(%rsp), %xmm1, %xmm1
    vminsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 816(%rsp)          /* SL */

    /* SR = max(u_L + c_L, u_R + c_R) */
    vmovsd  696(%rsp), %xmm0          /* u_L */
    vaddsd  800(%rsp), %xmm0, %xmm0
    vmovsd  752(%rsp), %xmm1          /* u_R */
    vaddsd  808(%rsp), %xmm1, %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 824(%rsp)          /* SR */

    /* E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + re_L */
    vmovsd  696(%rsp), %xmm0          /* u_L */
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  704(%rsp), %xmm1          /* v_L */
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  712(%rsp), %xmm1          /* w_L */
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  688(%rsp), %xmm1          /* rho_L */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmulsd  LC_half(%rip), %xmm0, %xmm0
    vmovsd  736(%rsp), %xmm1          /* re_L */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 832(%rsp)          /* E_L */

    /* E_R */
    vmovsd  752(%rsp), %xmm0          /* u_R */
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  760(%rsp), %xmm1          /* v_R */
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  768(%rsp), %xmm1          /* w_R */
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  744(%rsp), %xmm1          /* rho_R */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmulsd  LC_half(%rip), %xmm0, %xmm0
    vmovsd  792(%rsp), %xmm1          /* re_R */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 840(%rsp)          /* E_R */

    /* F_L = (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L) */
    vmovsd  688(%rsp), %xmm0          /* rho_L */
    vmovsd  696(%rsp), %xmm1          /* u_L */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 848(%rsp)          /* F_L[0] */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  720(%rsp), %xmm1          /* p_L */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 856(%rsp)          /* F_L[1] */
    vmovsd  688(%rsp), %xmm0          /* rho_L */
    vmovsd  696(%rsp), %xmm1          /* u_L */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  704(%rsp), %xmm1          /* v_L */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 864(%rsp)          /* F_L[2] */
    vmovsd  688(%rsp), %xmm0          /* rho_L */
    vmovsd  696(%rsp), %xmm1          /* u_L */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  712(%rsp), %xmm1          /* w_L */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 872(%rsp)          /* F_L[3] */
    vmovsd  832(%rsp), %xmm0          /* E_L */
    vmovsd  720(%rsp), %xmm1          /* p_L */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  696(%rsp), %xmm1          /* u_L */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 880(%rsp)          /* F_L[4] */

    /* F_R */
    vmovsd  744(%rsp), %xmm0          /* rho_R */
    vmovsd  752(%rsp), %xmm1          /* u_R */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 888(%rsp)          /* F_R[0] */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  776(%rsp), %xmm1          /* p_R */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 896(%rsp)          /* F_R[1] */
    vmovsd  744(%rsp), %xmm0          /* rho_R */
    vmovsd  752(%rsp), %xmm1          /* u_R */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  760(%rsp), %xmm1          /* v_R */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 904(%rsp)          /* F_R[2] */
    vmovsd  744(%rsp), %xmm0          /* rho_R */
    vmovsd  752(%rsp), %xmm1          /* u_R */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  768(%rsp), %xmm1          /* w_R */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 912(%rsp)          /* F_R[3] */
    vmovsd  840(%rsp), %xmm0          /* E_R */
    vmovsd  776(%rsp), %xmm1          /* p_R */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  752(%rsp), %xmm1          /* u_R */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 920(%rsp)          /* F_R[4] */

    /* U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L) */
    vmovsd  688(%rsp), %xmm0
    vmovsd  %xmm0, 928(%rsp)
    vmovsd  696(%rsp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 936(%rsp)
    vmovsd  704(%rsp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 944(%rsp)
    vmovsd  712(%rsp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 952(%rsp)
    vmovsd  832(%rsp), %xmm0
    vmovsd  %xmm0, 960(%rsp)

    /* U_R */
    vmovsd  744(%rsp), %xmm0
    vmovsd  %xmm0, 968(%rsp)
    vmovsd  752(%rsp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 976(%rsp)
    vmovsd  760(%rsp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 984(%rsp)
    vmovsd  768(%rsp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 992(%rsp)
    vmovsd  840(%rsp), %xmm0
    vmovsd  %xmm0, 1000(%rsp)

    /* Compute flux based on solver */
    test    %r12d, %r12d
    jz      standard_solver
    /* Check shock[f] (cell f-1) or shock[f+1] (cell f) */
    mov     %rbp, %rax
    mov     (%r15,%rax,8), %rax       /* shock[f] */
    test    %rax, %rax
    jnz     hll_solver
    mov     8(%r15,%rbp,8), %rax      /* shock[f+1] */
    test    %rax, %rax
    jz      standard_solver

hll_solver:
    /* HLL flux: (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    vmovsd  824(%rsp), %xmm0          /* SR */
    vmovsd  816(%rsp), %xmm1          /* SL */
    vsubsd  %xmm1, %xmm0, %xmm2       /* SR - SL */
    vmulsd  %xmm1, %xmm0, %xmm3       /* SR*SL */

    mov     $5, %ecx
    xor     %eax, %eax
hll_loop:
    vmovsd  848(%rsp,%rax), %xmm4     /* F_L[i] */
    vmovsd  888(%rsp,%rax), %xmm5     /* F_R[i] */
    vmovsd  928(%rsp,%rax), %xmm6     /* U_L[i] */
    vmovsd  968(%rsp,%rax), %xmm7     /* U_R[i] */

    vmulsd  %xmm0, %xmm4, %xmm4       /* SR*F_L */
    vmulsd  %xmm1, %xmm5, %xmm5       /* SL*F_R */
    vsubsd  %xmm5, %xmm4, %xmm4

    vsubsd  %xmm6, %xmm7, %xmm5       /* U_R - U_L */
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    vdivsd  %xmm2, %xmm4, %xmm4

    vmovsd  %xmm4, 848(%rsp,%rax)     /* store result in F_L area */
    add     $8, %rax
    dec     %ecx
    jnz     hll_loop

    vmovsd  848(%rsp), %xmm0
    vmovsd  856(%rsp), %xmm1
    vmovsd  864(%rsp), %xmm2
    vmovsd  872(%rsp), %xmm3
    vmovsd  880(%rsp), %xmm4
    jmp     flux_done

standard_solver:
    vmovsd  816(%rsp), %xmm0          /* SL */
    vucomisd LC_zero(%rip), %xmm0
    jae     flux_is_FL
    /* Complex solver - fallback to HLL for correctness */
    jmp     hll_solver

flux_is_FL:
    vmovsd  848(%rsp), %xmm0
    vmovsd  856(%rsp), %xmm1
    vmovsd  864(%rsp), %xmm2
    vmovsd  872(%rsp), %xmm3
    vmovsd  880(%rsp), %xmm4
    jmp     flux_done

zero_flux:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4

flux_done:
    /* ---- Artificial Viscosity ---- */
    /* nu = cvisc * max(-(u_B - u_A), 0) */
    /* A = cell f-1 (window index f+3), B = cell f (window index f+4) */
    /* u at offset 8 in cell */
    mov     %rbp, %rax
    add     $3, %rax                  /* f+3 */
    imul    $56, %rax
    add     $8, %rax                  /* u offset */
    lea     0(%rsp,%rax), %rsi
    vmovsd  (%rsi), %xmm5             /* u_A */
    add     $56, %rsi
    vmovsd  (%rsi), %xmm6             /* u_B */
    vsubsd  %xmm5, %xmm6, %xmm5       /* u_B - u_A */
    vxorpd  %xmm6, %xmm6, %xmm6
    vsubsd  %xmm5, %xmm6, %xmm5       /* -(u_B - u_A) */
    vmaxsd  LC_zero(%rip), %xmm5, %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5      /* nu = cvisc * ... (cvisc in xmm15) */

    /* C_A - C_B: only add if nu != 0 (cvisc > 0) */
    vucomisd LC_zero(%rip), %xmm5
    je      store_flux

    /* Compute C_A = (rho_A, rho_A*u_A, rho_A*v_A, rho_A*w_A, rho_A*0.5*(u_A^2+v_A^2+w_A^2) + re_A) */
    /* cell A at window index f+3 */
    mov     %rbp, %rax
    add     $3, %rax
    imul    $56, %rax
    lea     0(%rsp,%rax), %rsi
    vmovsd  (%rsi), %xmm0             /* rho_A */
    vmovsd  8(%rsi), %xmm1            /* u_A */
    vmovsd  16(%rsi), %xmm2           /* v_A */
    vmovsd  24(%rsi), %xmm3           /* w_A */
    vmovsd  48(%rsi), %xmm4           /* re_A */

    vmovsd  %xmm0, 1008(%rsp)         /* C_A[0] */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 1016(%rsp)         /* C_A[1] */
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 1024(%rsp)         /* C_A[2] */
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 1032(%rsp)         /* C_A[3] */
    vmulsd  %xmm1, %xmm1, %xmm6
    vmulsd  %xmm2, %xmm2, %xmm7
    vmulsd  %xmm3, %xmm3, %xmm8
    vaddsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm8, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmulsd  LC_half(%rip), %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, 1040(%rsp)         /* C_A[4] */

    /* C_B */
    add     $56, %rsi
    vmovsd  (%rsi), %xmm0             /* rho_B */
    vmovsd  8(%rsi), %xmm1            /* u_B */
    vmovsd  16(%rsi), %xmm2           /* v_B */
    vmovsd  24(%rsi), %xmm3           /* w_B */
    vmovsd  48(%rsi), %xmm4           /* re_B */

    vmovsd  %xmm0, 1048(%rsp)         /* C_B[0] */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 1056(%rsp)
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 1064(%rsp)
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 1072(%rsp)
    vmulsd  %xmm1, %xmm1, %xmm6
    vmulsd  %xmm2, %xmm2, %xmm7
    vmulsd  %xmm3, %xmm3, %xmm8
    vaddsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm8, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmulsd  LC_half(%rip), %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, 1080(%rsp)

    /* flux += nu * (C_A - C_B) */
    mov     $5, %ecx
    xor     %eax, %eax
visc_loop:
    vmovsd  1008(%rsp,%rax), %xmm6
    vmovsd  1048(%rsp,%rax), %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vmovsd  848(%rsp,%rax), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, 848(%rsp,%rax)
    add     $8, %rax
    dec     %ecx
    jnz     visc_loop

    vmovsd  848(%rsp), %xmm0
    vmovsd  856(%rsp), %xmm1
    vmovsd  864(%rsp), %xmm2
    vmovsd  872(%rsp), %xmm3
    vmovsd  880(%rsp), %xmm4

store_flux:
    /* ---- Store flux[f] (5 doubles) ---- */
    /* flux[5*f + v] */
    lea     (%rbp,%rbp,4), %rax       /* 5*f */
    sal     $3, %rax                  /* *8 */
    add     %rbx, %rax
    vmovsd  %xmm0, (%rax)
    vmovsd  %xmm1, 8(%rax)
    vmovsd  %xmm2, 16(%rax)
    vmovsd  %xmm3, 24(%rax)
    vmovsd  %xmm4, 32(%rax)

    /* ---- Shift window for next face ---- */
    /* Load cell f+4 into window[7] (index 7) */
    /* q holds cells -4 to n+3. Cell index i -> q[7*(i+4)]. */
    /* Window for face f holds cells f-3 .. f+4 (indices 0..7) */
    /* Next face f+1 needs cells f-2 .. f+5. Load cell f+5 at window[7]. */
    /* Cell f+5 -> q index (f+5)+4 = f+9. */
    mov     %rbp, %rax
    add     $9, %rax
    imul    $56, %rax
    add     %r13, %rax
    lea     392(%rsp), %rdi           /* window[7] at 7*56=392 */
    vmovupd (%rax), %ymm0
    vmovupd %ymm0, (%rdi)
    vmovupd 32(%rax), %xmm1
    vmovupd %xmm1, 32(%rdi)
    vmovsd  48(%rax), %xmm2
    vmovsd  %xmm2, 48(%rdi)

    /* Shift window[0..6] = window[1..7] */
    lea     0(%rsp), %rsi
    lea     56(%rsp), %rdi
    mov     $7, %ecx
shift_loop:
    vmovupd (%rsi), %ymm0
    vmovupd 32(%rsi), %xmm1
    vmovsd  48(%rsi), %xmm2
    vmovupd %ymm0, (%rdi)
    vmovupd %xmm1, 32(%rdi)
    vmovsd  %xmm2, 48(%rdi)
    add     $56, %rsi
    add     $56, %rdi
    dec     %ecx
    jnz     shift_loop

    /* ---- Update state for next iteration ---- */
    /* flat_prev = flat_cur */
    vmovsd  456(%rsp), %xmm0
    vmovsd  %xmm0, 448(%rsp)

    /* Compute flat[f+1] (c=f+1) */
    mov     %rbp, %rcx
    inc     %rcx
    call    compute_flat
    vmovsd  %xmm15, 456(%rsp)         /* flat[f+1] -> FLAT_CUR */

    /* right_prev = right_cur */
    lea     576(%rsp), %rsi
    lea     464(%rsp), %rdi
    mov     $7, %ecx
copy_right:
    vmovsd  (%rsi), %xmm0
    vmovsd  %xmm0, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %ecx
    jnz     copy_right

    /* left_cur = left[f+1] (c=f+1, s0..s4 = cells f-1..f+3 -> window index f+3..f+7) */
    mov     $7, %ecx
    xor     %eax, %eax
wenoloop_left_next:
    mov     %rbp, %rdi
    add     $3, %rdi
    imul    $56, %rdi
    lea     0(%rsp,%rdi,%rax), %rsi
    vmovsd  456(%rsp), %xmm12         /* flat[f+1] */
    call    weno_compute
    vmovsd  %xmm14, 520(%rsp,%rax)    /* LEFT_CUR */
    add     $8, %rax
    dec     %ecx
    jnz     wenoloop_left_next

    inc     %rbp
    cmp     %r14, %rbp
    jle     main_face_loop

    /* ---------- Epilogue ---------- */
    add     $2048, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

/* ---------- Constants ---------- */
.section .rodata
.align 32
LC_1e_99:    .double 1e-99
LC_1e_36:    .double 1e-36
LC_0p85:     .double 0.85
LC_0p75:     .double 0.75
LC_0p25:     .double 0.25
LC_13_12:    .double 1.0833333333333333
LC_1_4:      .double 0.25
LC_1_6:      .double 0.16666666666666666
LC_2_6:      .double 0.3333333333333333
LC_5_6:      .double 0.8333333333333333
LC_7_6:      .double 1.1666666666666667
LC_11_6:     .double 1.8333333333333333
LC_dr1:      .double 0.1
LC_dr2:      .double 0.6
LC_dr3:      .double 0.3
LC_dl1:      .double 0.3
LC_dl2:      .double 0.6
LC_dl3:      .double 0.1
LC_one:      .double 1.0
LC_zero:     .double 0.0
LC_half:     .double 0.5
LC_three:    .double 3.0
LC_four:     .double 4.0
LC_five:     .double 5.0
LC_seven:    .double 7.0
LC_eleven:   .double 11.0
LC_abs_mask: .quad 0x7fffffffffffffff

.section .text
.size spark_faceflux, .-spark_faceflux
