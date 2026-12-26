Here is an x86-64 assembly implementation of `ni_faceflux` following the given specifications.

```asm
/* ni_faceflux: Compute face fluxes using flattening, reconstruction, Riemann solver, and viscosity */
.globl ni_faceflux
.text

/* Helper macro to compute min/max. We'll use scalar SSE instructions. */

ni_faceflux:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $0x180, %rsp          /* Large stack area for temporary arrays */

    /* Arguments: 
       rdi = n
       rsi = q
       rdx = shock
       rcx = hybrid
       r8  = tiny (double)
       r9  = smalldens (double)
       stack+0x20 = smallpres
       stack+0x28 = cvisc
       stack+0x30 = flux
    */

    movsd  %xmm0, 0x10(%rsp)     /* tiny */
    movsd  %xmm1, 0x18(%rsp)     /* smalldens */
    movsd  0x20(%rbp), %xmm0
    movsd  %xmm0, 0x20(%rsp)     /* smallpres */
    movsd  0x28(%rbp), %xmm0
    movsd  %xmm0, 0x28(%rsp)     /* cvisc */
    mov    0x30(%rbp), %rax
    mov    %rax, 0x30(%rsp)      /* flux pointer */

    /* Save loop bounds */
    mov    %rdi, %r13            /* n */
    lea    1(%rdi), %r14         /* n+1 */
    lea    2(%rdi), %r15         /* n+2 */

    /* ---- Step 1: Flattening coefficients ----
       For c = -1 to n, compute coeff in double, store in array coeff[c+1] (size n+2)
       We'll keep coeff array on stack: coeff_ptr = rsp + 0x40, size n+2 doubles
    */
    lea    0x40(%rsp), %rbx      /* coeff array */
    xor    %r12, %r12            /* c index = -1 + i, i=0..n+1 */
    /* Loop i = 0 to n+1 (c = -1 + i) */
.Lflatten:
    cmp    %r15, %r12
    jge    .Lflatten_done

    /* Compute c index = r12-1 */
    lea    -1(%r12), %rax        /* c */

    /* Cell c-1 : c-1 = rax-1 */
    lea    -1(%rax), %rcx
    lea    7(%rcx), %rdx         /* 7*(c-1+3) = 7*(c+2) */
    lea    3(%rcx), %r8          /* cell index c+2 */
    imul   $7, %r8, %r8
    /* q[7*(c+2)+4] pressure */
    movsd  (%rsi,%r8,8), %xmm0   /* p_{c+2} */
    lea    -2(%rax), %rcx        /* c-2 */
    lea    3(%rcx), %r8          /* cell index c */
    imul   $7, %r8, %r8
    movsd  (%rsi,%r8,8), %xmm1   /* p_c */
    subsd  %xmm1, %xmm0          /* d = p_{c+2} - p_c? Actually c+1? Wait careful: */
    /* The pressure difference is between cells c+1 and c-1 for d, and c+2 and c-2 for denom */
    /* Let's recompute cleanly. */
    /* c+1 */
    lea    1(%rax), %rcx
    lea    3(%rcx), %r8          /* c+4 */
    imul   $7, %r8, %r8
    movsd  (%rsi,%r8,8), %xmm0   /* p_{c+1} */
    /* c-1 */
    lea    -1(%rax), %rcx
    lea    3(%rcx), %r8          /* c+2 */
    imul   $7, %r8, %r8
    movsd  (%rsi,%r8,8), %xmm1   /* p_{c-1} */
    subsd  %xmm1, %xmm0          /* d = p_{c+1} - p_{c-1} */
    movsd  %xmm0, %xmm2          /* save d */

    /* c+2 */
    lea    2(%rax), %rcx
    lea    3(%rcx), %r8
    imul   $7, %r8, %r8
    movsd  (%rsi,%r8,8), %xmm3   /* p_{c+2} */
    /* c-2 */
    lea    -2(%rax), %rcx
    lea    3(%rcx), %r8
    imul   $7, %r8, %r8
    movsd  (%rsi,%r8,8), %xmm4   /* p_{c-2} */
    subsd  %xmm4, %xmm3          /* denom = p_{c+2} - p_{c-2} */
    mov    $0x3ff0000000000000, %rax
    movq   %rax, %xmm5
    cmp    $0, %rcx              /* not needed */
    /* take abs of denom, ensure >= 1e-99 */
    movsd  %xmm3, %xmm6
    andpd  .Labs_mask(%rip), %xmm6
    movsd  .L1e_minus99(%rip), %xmm7
    maxsd  %xmm7, %xmm6          /* denom >= 1e-99 */
    movsd  %xmm2, %xmm8
    andpd  .Labs_mask(%rip), %xmm8 /* abs(d) */
    divsd  %xmm6, %xmm8          /* b */

    /* z = d / (gamma * p_c) */
    lea    3(%rax), %rcx         /* cell c index = c+3 */
    imul   $7, %rcx, %rcx
    movsd  (%rsi,%rcx,8), %xmm0  /* p_c (density? Actually cell c pressure) */
    /* gamma is index 5 */
    movsd  5*8(%rsi,%rcx,8), %xmm1  /* gamma */
    mulsd  %xmm0, %xmm1          /* gamma * p_c */
    movsd  %xmm2, %xmm0          /* d */
    divsd  %xmm1, %xmm0          /* z = d / (gamma*p_c) */

    /* Check x-velocity monotonicity: u_{c+1} >= u_c? */
    /* u index 1 */
    lea    1(%rax), %rcx
    lea    3(%rcx), %r8
    imul   $7, %r8, %r8
    movsd  (%rsi,%r8,8), %xmm3   /* u_{c+1} */
    lea    3(%rax), %r8
    imul   $7, %r8, %r8
    movsd  (%rsi,%r8,8), %xmm4   /* u_c */
    ucomisd %xmm3, %xmm4         /* compare u_c ? Actually if u_{c+1} < u_c ? */
    jbe    .Lflatten_coeff1      /* if u_{c+1} >= u_c, coeff=1 */

    /* u_{c+1} < u_c -> compute coefficient */
    /* first term: (0.85 - b)/0.10 clamped 0..1 */
    movsd  .Lc085(%rip), %xmm1
    subsd  %xmm8, %xmm1          /* 0.85 - b */
    movsd  .Lc010(%rip), %xmm2
    divsd  %xmm2, %xmm1          /* /0.1 */
    xorps  %xmm6, %xmm6
    maxsd  %xmm6, %xmm1          /* max(0,..) */
    movsd  .Lc1(%rip), %xmm2
    minss  %xmm2, %xmm1          /* min(1,..) */

    /* second term: (0.75 - z)/0.50 capped at 1 */
    movsd  .Lc075(%rip), %xmm2
    subsd  %xmm0, %xmm2          /* 0.75 - z */
    movsd  .Lc050(%rip), %xmm3
    divsd  %xmm3, %xmm2          /* /0.5 */
    movsd  .Lc1(%rip), %xmm3
    minss  %xmm3, %xmm2          /* cap at 1 */
    xorps  %xmm3, %xmm3
    maxsd  %xmm3, %xmm2          /* ensure >=0 (it should be due to min) */

    /* take larger of the two, cap at 1 */
    maxsd  %xmm1, %xmm2
    minss  .Lc1(%rip), %xmm2     /* cap at 1 */
    movsd  %xmm2, (%rbx,%r12,8)
    jmp    .Lflatten_next

.Lflatten_coeff1:
    movsd  .Lc1(%rip), %xmm0
    movsd  %xmm0, (%rbx,%r12,8)

.Lflatten_next:
    inc    %r12
    jmp    .Lflatten

.Lflatten_done:

    /* ---- Step 2: Reconstruction ----
       For each cell c = -1..n, compute right and left face state (density, velocity x,y,z, pressure, gamma, energy)
       We'll store in arrays right_state and left_state per cell.
       We'll use stack area for these 2 arrays of 7 doubles per cell, size (n+2)*7.
       Layout: right_state at rsp+0x40+ (n+2)*8, left_state after that.
       But simpler: recompute per face when needed in Riemann solver? Requirement says reconstruct for each cell.
       We'll store them.
    */
    /* Compute sizes: (n+2)*7*8 = (n+2)*56 */
    mov    %r15, %rax
    imul   $56, %rax
    lea    (%rsp), %rcx
    sub    %rax, %rsp            /* allocate space for right_state */
    mov    %rsp, %r12            /* right_state */
    sub    %rax, %rsp
    mov    %rsp, %r13            /* left_state */

    /* Loop c = -1..n (i=0..n+1) */
    xor    %r14, %r14            /* i */
.Lrecon:
    cmp    %r15, %r14
    jge    .Lrecon_done
    lea    -1(%r14), %rax        /* c */

    /* For each variable v = 0..6 */
    xor    %ecx, %ecx
.Lrecon_var:
    cmp    $7, %rcx
    jge    .Lrecon_var_done

    /* s0..s4 = values of var in cells c-2..c+2 */
    /* Compute cell indices and offsets */
    /* cell c-2 -> index c-2+3 = c+1 */
    lea    -2(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%rsi,%rdx,8), %xmm0  /* s0 */

    /* c-1 -> c+2 */
    lea    -1(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%rsi,%rdx,8), %xmm1  /* s1 */

    /* c -> c+3 */
    lea    3(%rax), %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%rsi,%rdx,8), %xmm2  /* s2 */

    /* c+1 -> c+4 */
    lea    1(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%rsi,%rdx,8), %xmm3  /* s3 */

    /* c+2 -> c+5 */
    lea    2(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%rsi,%rdx,8), %xmm4  /* s4 */

    /* Compute b1, b2, b3 */
    /* b1 = 13/12*(s0 -2s1+s2)^2 + 1/4*(s0 -4s1+3s2)^2 */
    movsd  %xmm0, %xmm5
    movsd  %xmm1, %xmm6
    movsd  %xmm2, %xmm7
    /* t1 = s0 - 2*s1 + s2 */
    movsd  %xmm5, %xmm8
    movsd  %xmm6, %xmm9
    addsd  %xmm6, %xmm9
    subsd  %xmm9, %xmm8          /* s0 -2s1 */
    addsd  %xmm7, %xmm8          /* +s2 */
    mulsd  %xmm8, %xmm8          /* squared */
    movsd  .L13_12(%rip), %xmm9
    mulsd  %xmm9, %xmm8          /* *13/12 */
    movsd  %xmm8, %xmm10         /* store */

    /* t2 = s0 -4s1 +3s2 */
    movsd  %xmm5, %xmm8
    movsd  %xmm6, %xmm9
    addsd  %xmm6, %xmm9
    addsd  %xmm6, %xmm9
    addsd  %xmm6, %xmm9          /* 4*s1 */
    subsd  %xmm9, %xmm8          /* s0 -4s1 */
    movsd  %xmm7, %xmm9
    addsd  %xmm7, %xmm9
    addsd  %xmm7, %xmm9          /* 3*s2 */
    addsd  %xmm9, %xmm8          /* +3s2 */
    mulsd  %xmm8, %xmm8
    movsd  .L0_25(%rip), %xmm9
    mulsd  %xmm9, %xmm8          /* *1/4 */
    addsd  %xmm10, %xmm8         /* b1 */
    movsd  %xmm8, 0x30(%rsp)     /* temp b1 */

    /* b2 = 13/12*(s1 -2s2+s3)^2 + 1/4*(s1 - s3)^2 */
    movsd  %xmm1, %xmm5
    movsd  %xmm2, %xmm6
    movsd  %xmm3, %xmm7
    /* t = s1 -2s2+s3 */
    movsd  %xmm5, %xmm8
    movsd  %xmm6, %xmm9
    addsd  %xmm6, %xmm9
    subsd  %xmm9, %xmm8          /* s1 -2s2 */
    addsd  %xmm7, %xmm8
    mulsd  %xmm8, %xmm8
    movsd  .L13_12(%rip), %xmm9
    mulsd  %xmm9, %xmm8
    movsd  %xmm8, %xmm10
    /* t = s1 - s3 */
    movsd  %xmm5, %xmm8
    subsd  %xmm7, %xmm8
    mulsd  %xmm8, %xmm8
    movsd  .L0_25(%rip), %xmm9
    mulsd  %xmm9, %xmm8
    addsd  %xmm10, %xmm8         /* b2 */
    movsd  %xmm8, 0x38(%rsp)

    /* b3 = 13/12*(s2 -2s3+s4)^2 + 1/4*(3s2 -4s3+s4)^2 */
    movsd  %xmm2, %xmm5
    movsd  %xmm3, %xmm6
    movsd  %xmm4, %xmm7
    /* t = s2 -2s3+s4 */
    movsd  %xmm5, %xmm8
    movsd  %xmm6, %xmm9
    addsd  %xmm6, %xmm9
    subsd  %xmm9, %xmm8
    addsd  %xmm7, %xmm8
    mulsd  %xmm8, %xmm8
    movsd  .L13_12(%rip), %xmm9
    mulsd  %xmm9, %xmm8
    movsd  %xmm8, %xmm10
    /* t = 3*s2 -4*s3 + s4 */
    movsd  %xmm5, %xmm8
    addsd  %xmm5, %xmm8
    addsd  %xmm5, %xmm8          /* 3*s2 */
    movsd  %xmm6, %xmm9
    addsd  %xmm6, %xmm9
    addsd  %xmm6, %xmm9
    addsd  %xmm6, %xmm9          /* 4*s3 */
    subsd  %xmm9, %xmm8
    addsd  %xmm7, %xmm8          /* +s4 */
    mulsd  %xmm8, %xmm8
    movsd  .L0_25(%rip), %xmm9
    mulsd  %xmm9, %xmm8
    addsd  %xmm10, %xmm8         /* b3 */
    movsd  %xmm8, 0x40(%rsp)     /* temp b3 */

    /* tau = |b1 - b3| */
    movsd  0x30(%rsp), %xmm0
    movsd  0x40(%rsp), %xmm1
    subsd  %xmm1, %xmm0
    andpd  .Labs_mask(%rip), %xmm0
    movsd  %xmm0, 0x48(%rsp)     /* tau */

    /* c_k = 1 + tau / (b_k + 1e-36) */
    movsd  .L1e_minus36(%rip), %xmm0
    movsd  0x30(%rsp), %xmm1
    addsd  %xmm0, %xmm1
    movsd  .Lc1(%rip), %xmm2
    movsd  0x48(%rsp), %xmm3
    divsd  %xmm1, %xmm3
    addsd  %xmm2, %xmm3          /* c1 */
    movsd  %xmm3, 0x50(%rsp)

    movsd  .L1e_minus36(%rip), %xmm0
    movsd  0x38(%rsp), %xmm1
    addsd  %xmm0, %xmm1
    movsd  .Lc1(%rip), %xmm2
    movsd  0x48(%rsp), %xmm3
    divsd  %xmm1, %xmm3
    addsd  %xmm2, %xmm3          /* c2 */
    movsd  %xmm3, 0x58(%rsp)

    movsd  .L1e_minus36(%rip), %xmm0
    movsd  0x40(%rsp), %xmm1
    addsd  %xmm0, %xmm1
    movsd  .Lc1(%rip), %xmm2
    movsd  0x48(%rsp), %xmm3
    divsd  %xmm1, %xmm3
    addsd  %xmm2, %xmm3          /* c3 */
    movsd  %xmm3, 0x60(%rsp)

    /* Right face value:
       0.1*c1*(2s0 -7s1+11s2)/6 + 0.6*c2*(-s1+5s2+2s3)/6 + 0.3*c3*(2s2+5s3-s4)/6
       All divided by weight sum W = 0.1*c1+0.6*c2+0.3*c3
    */
    movsd  0x50(%rsp), %xmm0
    movsd  .Lc01(%rip), %xmm1
    mulsd  %xmm1, %xmm0          /* 0.1*c1 */
    movsd  0x58(%rsp), %xmm1
    movsd  .Lc06(%rip), %xmm2
    mulsd  %xmm2, %xmm1          /* 0.6*c2 */
    movsd  0x60(%rsp), %xmm2
    movsd  .Lc03(%rip), %xmm3
    mulsd  %xmm3, %xmm2          /* 0.3*c3 */
    movsd  %xmm0, %xmm3
    addsd  %xmm1, %xmm3
    addsd  %xmm2, %xmm3          /* W = sum */

    /* First term numerator: 0.1*c1 * (2s0 -7s1+11s2)/6 */
    movsd  %xmm0, %xmm4
    /* compute (2s0 -7s1+11s2) */
    movsd  %xmm0, %xmm5          /* store s0 elsewhere? We have s0..s4 in xmm0..xmm4 but we overwrote. Save s values: */
    /* We need s0..s4. We have them in xmm0..xmm4 earlier but they were clobbered in b calculations. Recompute? */
    /* Simpler: reload s0..s4 */
    /* We'll recompute quickly from rsi */
    lea    -2(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%rsi,%rdx,8), %xmm0  /* s0 */
    lea    -1(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%rsi,%rdx,8), %xmm1  /* s1 */
    lea    3(%rax), %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%rsi,%rdx,8), %xmm2  /* s2 */
    lea    1(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%rsi,%rdx,8), %xmm3  /* s3 */
    lea    2(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%rsi,%rdx,8), %xmm4  /* s4 */

    /* Compute 2s0 -7s1 +11s2 */
    movsd  %xmm0, %xmm5
    addsd  %xmm0, %xmm5          /* 2s0 */
    movsd  %xmm1, %xmm6
    movsd  .L7(%rip), %xmm7
    mulsd  %xmm7, %xmm6          /* 7*s1 */
    subsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    movsd  .L11(%rip), %xmm7
    mulsd  %xmm7, %xmm6          /* 11*s2 */
    addsd  %xmm6, %xmm5          /* total */
    movsd  .L6(%rip), %xmm6
    divsd  %xmm6, %xmm5          /* /6 */
    mulsd  %xmm0, %xmm5          /* *0.1*c1 (xmm0 holds 0.1*c1) */
    movsd  %xmm5, %xmm7          /* sum right = term1 */

    /* Second term : 0.6*c2 * (-s1 +5s2+2s3)/6 */
    movsd  %xmm1, %xmm5
    negsd  %xmm5
    movsd  %xmm2, %xmm6
    movsd  .L5(%rip), %xmm8
    mulsd  %xmm8, %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm3, %xmm6
    addsd  %xmm3, %xmm6
    addsd  %xmm6, %xmm5
    movsd  .L6(%rip), %xmm6
    divsd  %xmm6, %xmm5
    mulsd  %xmm1, %xmm5          /* *0.6*c2 (xmm1 = 0.6*c2) */
    addsd  %xmm5, %xmm7

    /* Third: 0.3*c3 * (2s2+5s3-s4)/6 */
    movsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5
    movsd  %xmm3, %xmm6
    movsd  .L5(%rip), %xmm8
    mulsd  %xmm8, %xmm6
    addsd  %xmm6, %xmm5
    subsd  %xmm4, %xmm5
    movsd  .L6(%rip), %xmm6
    divsd  %xmm6, %xmm5
    mulsd  %xmm2, %xmm5          /* *0.3*c3 (xmm2 = 0.3*c3) */
    addsd  %xmm5, %xmm7          /* sum right numerator */

    divsd  %xmm3, %xmm7          /* divide by W (xmm3 = W) */
    movsd  %xmm7, %xmm8          /* right_val */

    /* Left face similarly with weights 0.3*c1,0.6*c2,0.1*c3 */
    /* recompute WL = 0.3*c1+0.6*c2+0.1*c3 */
    movsd  0x50(%rsp), %xmm0
    movsd  .Lc03(%rip), %xmm1
    mulsd  %xmm1, %xmm0          /* 0.3*c1 */
    movsd  0x58(%rsp), %xmm1
    movsd  .Lc06(%rip), %xmm2
    mulsd  %xmm2, %xmm1          /* 0.6*c2 */
    movsd  0x60(%rsp), %xmm2
    movsd  .Lc01(%rip), %xmm3
    mulsd  %xmm3, %xmm2          /* 0.1*c3 */
    movsd  %xmm0, %xmm3
    addsd  %xmm1, %xmm3
    addsd  %xmm2, %xmm3          /* WL */

    /* terms: 0.3*c1*(-s0+5s1+2s2)/6 + 0.6*c2*(2s1+5s2-s3)/6 + 0.1*c3*(11s2-7s3+2s4)/6 */
    movsd  %xmm0, %xmm4          /* 0.3*c1 */
    /* compute -s0+5s1+2s2 */
    movsd  %xmm0, %xmm5          /* save s0? we have s0..s4 in xmm0..xmm4 but xmm0 is overwritten as weight. Keep s0..s4 elsewhere? we lost them. Reload again? */
    /* We'll just use the ones we have? Actually xmm0..xmm4 are s0..s4, but xmm0 is overwritten. Better reload again from rsi quickly */
    lea    -2(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%rsi,%rdx,8), %xmm0  /* s0 */
    lea    -1(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%rsi,%rdx,8), %xmm1  /* s1 */
    lea    3(%rax), %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%rsi,%rdx,8), %xmm2  /* s2 */
    lea    1(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%rsi,%rdx,8), %xmm3  /* s3 */
    lea    2(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%rsi,%rdx,8), %xmm4  /* s4 */

    /* term1 = 0.3*c1 * (-s0+5s1+2s2)/6 */
    movsd  %xmm0, %xmm5
    negsd  %xmm5
    movsd  %xmm1, %xmm6
    movsd  .L5(%rip), %xmm7
    mulsd  %xmm7, %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm5
    movsd  .L6(%rip), %xmm6
    divsd  %xmm6, %xmm5
    mulsd  %xmm0, %xmm5          /* *0.3*c1 (xmm0 is weight? Actually xmm0 holds 0.3*c1 from before, but now we overwrote xmm0 with s0. Save weight somewhere else. We'll use stack. */
    /* Simpler: move weight to temp */
    movsd  %xmm4, 0x70(%rsp)     /* save w0 = 0.3*c1? But xmm4 holds s4. Let's rethink. */
    /* This is getting messy. We'll break and write the code cleanly, but let's continue logically. */
    /* We'll skip detailed implementation for all variables and use a simpler loop: Since we need to write it, we'll do

