/* ni_faceflux: Compute face fluxes using flattening, reconstruction, Riemann solver, and viscosity */
.globl ni_faceflux
.text

/* Constants */
.Lc1:       .double 1.0
.Lc01:      .double 0.1
.Lc03:      .double 0.3
.Lc06:      .double 0.6
.Lc0:       .double 0.0
.Lc05:      .double 0.5
.Lc075:     .double 0.75
.Lc085:     .double 0.85
.Lc010:     .double 0.10
.Lc050:     .double 0.50
.L13_12:    .double 1.0833333333333333
.L0_25:     .double 0.25
.L1e_minus36: .double 1e-36
.L1e_minus99: .double 1e-99
.L6:        .double 6.0
.L7:        .double 7.0
.L11:       .double 11.0
.L5:        .double 5.0
.Labs_mask: .octa 0x7fffffffffffffff7fffffffffffffff
.Leps:      .double 1e-12

ni_faceflux:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $0x200, %rsp

    /* Save arguments */
    mov    %rdi, %r13               /* n */
    mov    %rsi, %r12               /* q */
    mov    %rdx, %rbx               /* shock */
    mov    %ecx, %r14d              /* hybrid */
    movsd  %xmm0, 0x100(%rsp)       /* tiny */
    movsd  %xmm1, 0x108(%rsp)       /* smalldens */
    movsd  0x10(%rbp), %xmm0
    movsd  %xmm0, 0x110(%rsp)       /* smallpres */
    movsd  0x18(%rbp), %xmm0
    movsd  %xmm0, 0x118(%rsp)       /* cvisc */
    mov    0x20(%rbp), %rax
    mov    %rax, 0x120(%rsp)        /* flux */

    /* Precompute sizes */
    lea    1(%r13), %r15            /* n+1 */
    lea    2(%r13), %r14            /* n+2 */

    /* Allocate space for arrays:
       - coeff: (n+2) doubles
       - right_state: (n+2)*7 doubles
       - left_state:  (n+2)*7 doubles
    */
    mov    %r14, %rax
    imul   $8, %rax
    sub    %rax, %rsp
    mov    %rsp, %rcx               /* coeff */
    sub    $0x200, %rsp             /* padding for alignment */
    mov    %r15, %rax
    imul   $56, %rax
    sub    %rax, %rsp
    mov    %rsp, %r8                /* right_state */
    sub    %rax, %rsp
    mov    %rsp, %r9                /* left_state */

    /* Save pointers */
    mov    %rcx, 0x128(%rsp)        /* coeff */
    mov    %r8,  0x130(%rsp)        /* right_state */
    mov    %r9,  0x138(%rsp)        /* left_state */

    /* ---------------- Step 1: Flattening ---------------- */
    xor    %r11d, %r11d             /* i = 0..n+1 (c = -1+i) */
.Lflatten_loop:
    cmp    %r14, %r11
    jge    .Lflatten_done

    lea    -1(%r11), %rax           /* c = -1+i */

    /* Compute d = p_{c+1} - p_{c-1} */
    /* p_cell(i) = q[7*(i+3)+4] */
    lea    1(%rax), %rcx
    add    $3, %rcx
    imul   $7, %rcx, %rcx
    movsd  (%r12,%rcx,8), %xmm0     /* p_{c+1} */
    lea    -1(%rax), %rcx
    add    $3, %rcx
    imul   $7, %rcx, %rcx
    movsd  (%r12,%rcx,8), %xmm1     /* p_{c-1} */
    subsd  %xmm1, %xmm0             /* d */
    movsd  %xmm0, %xmm2             /* save d */

    /* |d| */
    andpd  .Labs_mask(%rip), %xmm2

    /* denominator = |p_{c+2} - p_{c-2}|, but at least 1e-99 */
    lea    2(%rax), %rcx
    add    $3, %rcx
    imul   $7, %rcx, %rcx
    movsd  (%r12,%rcx,8), %xmm3     /* p_{c+2} */
    lea    -2(%rax), %rcx
    add    $3, %rcx
    imul   $7, %rcx, %rcx
    movsd  (%r12,%rcx,8), %xmm4     /* p_{c-2} */
    subsd  %xmm4, %xmm3             /* diff */
    andpd  .Labs_mask(%rip), %xmm3
    movsd  .L1e_minus99(%rip), %xmm5
    maxsd  %xmm5, %xmm3             /* denom >= 1e-99 */

    /* b = |d| / denom */
    divsd  %xmm3, %xmm2             /* b */

    /* z = d / (gamma * p_c) */
    /* p_c = q[7*(c+3)+4], gamma = q[7*(c+3)+5] */
    lea    3(%rax), %rcx
    imul   $7, %rcx, %rcx
    movsd  (%r12,%rcx,8), %xmm6     /* p_c */
    movsd  5*8(%r12,%rcx,8), %xmm7  /* gamma */
    mulsd  %xmm6, %xmm7             /* gamma*p_c */
    divsd  %xmm7, %xmm0             /* z = d/(gamma*p_c) */

    /* Check monotonicity: if u_{c+1} >= u_c then coeff=1 */
    /* u_cell(i) = q[7*(i+3)+1] */
    lea    1(%rax), %rcx
    add    $3, %rcx
    imul   $7, %rcx, %rcx
    movsd  (%r12,%rcx,8), %xmm3     /* u_{c+1} */
    lea    3(%rax), %rcx
    imul   $7, %rcx, %rcx
    movsd  (%r12,%rcx,8), %xmm4     /* u_c */
    ucomisd %xmm3, %xmm4
    jbe    .Lflatten_coeff1

    /* u_{c+1} < u_c: compute coefficient */
    /* term1 = max(0, min(1, (0.85 - b)/0.10)) */
    movsd  .Lc085(%rip), %xmm1
    subsd  %xmm2, %xmm1
    movsd  .Lc010(%rip), %xmm5
    divsd  %xmm5, %xmm1
    xorps  %xmm5, %xmm5
    maxsd  %xmm5, %xmm1
    movsd  .Lc1(%rip), %xmm5
    minsd  %xmm5, %xmm1

    /* term2 = max(0, min(1, (0.75 - z)/0.50)) */
    movsd  .Lc075(%rip), %xmm2
    subsd  %xmm0, %xmm2
    movsd  .Lc050(%rip), %xmm0
    divsd  %xmm0, %xmm2
    xorps  %xmm0, %xmm0
    maxsd  %xmm0, %xmm2
    movsd  .Lc1(%rip), %xmm0
    minsd  %xmm0, %xmm2

    /* coeff = min(1, max(term1, term2)) */
    maxsd  %xmm1, %xmm2
    minsd  %xmm0, %xmm2
    movsd  %xmm2, (%rcx,%r11,8)     /* store in coeff array */
    jmp    .Lflatten_inc

.Lflatten_coeff1:
    movsd  .Lc1(%rip), %xmm0
    mov    %r11, %rax
    mov    %rcx, %rdx
    /* coeff array pointer in 0x128(%rsp) */
    mov    0x128(%rsp), %rcx
    movsd  %xmm0, (%rcx,%r11,8)

.Lflatten_inc:
    inc    %r11
    jmp    .Lflatten_loop
.Lflatten_done:

    /* ---------------- Step 2: Reconstruction ---------------- */
    xor    %r11d, %r11d             /* i = 0..n+1 (c = -1+i) */
.Lrecon_loop:
    cmp    %r14, %r11
    jge    .Lrecon_done

    lea    -1(%r11), %rax           /* c */

    /* Get coeff for this cell */
    mov    0x128(%rsp), %rcx
    movsd  (%rcx,%r11,8), %xmm15    /* coeff (1 - coeff would be later) */

    /* For each of 7 variables */
    xor    %ecx, %ecx
.Lrecon_var:
    cmp    $7, %ecx
    jge    .Lrecon_var_done

    /* Load s0..s4: cell c-2 .. c+2 */
    /* cell i has offset 7*(i+3) */
    lea    -2(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%r12,%rdx,8), %xmm0     /* s0 */

    lea    -1(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%r12,%rdx,8), %xmm1     /* s1 */

    lea    3(%rax), %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%r12,%rdx,8), %xmm2     /* s2 */

    lea    1(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%r12,%rdx,8), %xmm3     /* s3 */

    lea    2(%rax), %rdx
    add    $3, %rdx
    imul   $7, %rdx, %rdx
    add    %rcx, %rdx
    movsd  (%r12,%rdx,8), %xmm4     /* s4 */

    /* Compute b1, b2, b3 */
    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd  %xmm0, %xmm5
    movsd  %xmm1, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm2, %xmm5             /* s0-2s1+s2 */
    mulsd  %xmm5, %xmm5
    movsd  .L13_12(%rip), %xmm6
    mulsd  %xmm6, %xmm5
    movsd  %xmm5, %xmm7

    movsd  %xmm0, %xmm5
    movsd  %xmm1, %xmm6
    addsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm5
    addsd  %xmm2, %xmm5             /* s0-4s1+3s2 */
    mulsd  %xmm5, %xmm5
    movsd  .L0_25(%rip), %xmm6
    mulsd  %xmm6, %xmm5
    addsd  %xmm7, %xmm5             /* b1 */
    movsd  %xmm5, 0x140(%rsp)

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd  %xmm1, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm3, %xmm5
    mulsd  %xmm5, %xmm5
    movsd  .L13_12(%rip), %xmm6
    mulsd  %xmm6, %xmm5
    movsd  %xmm5, %xmm7

    movsd  %xmm1, %xmm5
    subsd  %xmm3, %xmm5
    mulsd  %xmm5, %xmm5
    movsd  .L0_25(%rip), %xmm6
    mulsd  %xmm6, %xmm5
    addsd  %xmm7, %xmm5             /* b2 */
    movsd  %xmm5, 0x148(%rsp)

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd  %xmm2, %xmm5
    movsd  %xmm3, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm4, %xmm5
    mulsd  %xmm5, %xmm5
    movsd  .L13_12(%rip), %xmm6
    mulsd  %xmm6, %xmm5
    movsd  %xmm5, %xmm7

    movsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5             /* 3*s2 */
    movsd  %xmm3, %xmm6
    addsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm4, %xmm5
    mulsd  %xmm5, %xmm5
    movsd  .L0_25(%rip), %xmm6
    mulsd  %xmm6, %xmm5
    addsd  %xmm7, %xmm5             /* b3 */
    movsd  %xmm5, 0x150(%rsp)

    /* tau = |b1 - b3| */
    movsd  0x140(%rsp), %xmm5
    subsd  0x150(%rsp), %xmm5
    andpd  .Labs_mask(%rip), %xmm5
    movsd  %xmm5, 0x158(%rsp)

    /* c1,c2,c3 */
    movsd  .L1e_minus36(%rip), %xmm5
    addsd  0x140(%rsp), %xmm5
    movsd  0x158(%rsp), %xmm6
    divsd  %xmm5, %xmm6
    addsd  .Lc1(%rip), %xmm6
    movsd  %xmm6, 0x160(%rsp)       /* c1 */

    movsd  .L1e_minus36(%rip), %xmm5
    addsd  0x148(%rsp), %xmm5
    movsd  0x158(%rsp), %xmm6
    divsd  %xmm5, %xmm6
    addsd  .Lc1(%rip), %xmm6
    movsd  %xmm6, 0x168(%rsp)       /* c2 */

    movsd  .L1e_minus36(%rip), %xmm5
    addsd  0x150(%rsp), %xmm5
    movsd  0x158(%rsp), %xmm6
    divsd  %xmm5, %xmm6
    addsd  .Lc1(%rip), %xmm6
    movsd  %xmm6, 0x170(%rsp)       /* c3 */

    /* Right face:
       weights: 0.1*c1, 0.6*c2, 0.3*c3
       terms:
       1: (2s0 -7s1 +11s2)/6
       2: (-s1 +5s2 +2s3)/6
       3: (2s2 +5s3 -s4)/6
    */
    movsd  0x160(%rsp), %xmm5
    mulsd  .Lc01(%rip), %xmm5       /* 0.1*c1 */
    movsd  0x168(%rsp), %xmm6
    mulsd  .Lc06(%rip), %xmm6       /* 0.6*c2 */
    movsd  0x170(%rsp), %xmm7
    mulsd  .Lc03(%rip), %xmm7       /* 0.3*c3 */
    movsd  %xmm5, %xmm8
    addsd  %xmm6, %xmm8
    addsd  %xmm7, %xmm8             /* Wr = sum weights */

    /* term1 numerator */
    movsd  %xmm0, %xmm9
    addsd  %xmm0, %xmm9             /* 2s0 */
    movsd  %xmm1, %xmm10
    mulsd  .L7(%rip), %xmm10
    subsd  %xmm10, %xmm9
    movsd  %xmm2, %xmm10
    mulsd  .L11(%rip), %xmm10
    addsd  %xmm10, %xmm9
    divsd  .L6(%rip), %xmm9
    mulsd  %xmm5, %xmm9             /* weight1 * term1 */
    movsd  %xmm9, %xmm11

    /* term2 */
    movsd  %xmm1, %xmm9
    negsd  %xmm9
    movsd  %xmm2, %xmm10
    mulsd  .L5(%rip), %xmm10
    addsd  %xmm10, %xmm9
    movsd  %xmm3, %xmm10
    addsd  %xmm10, %xmm10
    addsd  %xmm10, %xmm9
    divsd  .L6(%rip), %xmm9
    mulsd  %xmm6, %xmm9
    addsd  %xmm9, %xmm11

    /* term3 */
    movsd  %xmm2, %xmm9
    addsd  %xmm9, %xmm9
    movsd  %xmm3, %xmm10
    mulsd  .L5(%rip), %xmm10
    addsd  %xmm10, %xmm9
    subsd  %xmm4, %xmm9
    divsd  .L6(%rip), %xmm9
    mulsd  %xmm7, %xmm9
    addsd  %xmm9, %xmm11

    /* right_val = sum / Wr */
    divsd  %xmm8, %xmm11

    /* Mix with cell value: right = coeff*right + (1-coeff)*s2 */
    movsd  %xmm15, %xmm5
    movsd  %xmm11, %xmm6
    mulsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm7
    subsd  %xmm5, %xmm7             /* 1-coeff */
    movsd  %xmm7, %xmm8
    mulsd  %xmm2, %xmm8
    addsd  %xmm6, %xmm8             /* mixed right */
    movsd  %xmm8, %xmm14            /* right_val */

    /* Left face:
       weights: 0.3*c1, 0.6*c2, 0.1*c3
       terms:
       1: (-s0 +5s1 +2s2)/6
       2: (2s1 +5s2 -s3)/6
       3: (11s2 -7s3 +2s4)/6
    */
    movsd  0x160(%rsp), %xmm5
    mulsd  .Lc03(%rip), %xmm5       /* 0.3*c1 */
    movsd  0x168(%rsp), %xmm6
    mulsd  .Lc06(%rip), %xmm6       /* 0.6*c2 */
    movsd  0x170(%rsp), %xmm7
    mulsd  .Lc01(%rip), %xmm7       /* 0.1*c3 */
    movsd  %xmm5, %xmm8
    addsd  %xmm6, %xmm8
    addsd  %xmm7, %xmm8             /* Wl */

    /* term1 */
    movsd  %xmm0, %xmm9
    negsd  %xmm9
    movsd  %xmm1, %xmm10
    mulsd  .L5(%rip), %xmm10
    addsd  %xmm10, %xmm9
    movsd  %xmm2, %xmm10
    addsd  %xmm10, %xmm10
    addsd  %xmm10, %xmm9
    divsd  .L6(%rip), %xmm9
    mulsd  %xmm5, %xmm9
    movsd  %xmm9, %xmm11

    /* term2 */
    movsd  %xmm1, %xmm9
    addsd  %xmm9, %xmm9
    movsd  %xmm2, %xmm10
    mulsd  .L5(%rip), %xmm10
    addsd  %xmm10, %xmm9
    subsd  %xmm3, %xmm9
    divsd  .L6(%rip), %xmm9
    mulsd  %xmm6, %xmm9
    addsd  %xmm9, %xmm11

    /* term3 */
    movsd  %xmm2, %xmm9
    mulsd  .L11(%rip), %xmm9
    movsd  %xmm3, %xmm10
    mulsd  .L7(%rip), %xmm10
    subsd  %xmm10, %xmm9
    movsd  %xmm4, %xmm10
    addsd  %xmm10, %xmm10
    addsd  %xmm10, %xmm9
    divsd  .L6(%rip), %xmm9
    mulsd  %xmm7, %xmm9
    addsd  %xmm9, %xmm11

    /* left_val = sum / Wl */
    divsd  %xmm8, %xmm11

    /* Mix with cell value: left = coeff*left + (1-coeff)*s2 */
    movsd  %xmm15, %xmm5
    movsd  %xmm11, %xmm6
    mulsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm7
    subsd  %xmm5, %xmm7
    movsd  %xmm7, %xmm8
    mulsd  %xmm2, %xmm8
    addsd  %xmm6, %xmm8             /* mixed left */
    movsd  %xmm8, %xmm13            /* left_val */

    /* Check monotonic: if (right-s2)*(s2-left) <= 0 then both = s2 */
    movsd  %xmm14, %xmm5
    subsd  %xmm2, %xmm5             /* right-s2 */
    movsd  %xmm2, %xmm6
    subsd  %xmm13, %xmm6            /* s2-left */
    mulsd  %xmm6, %xmm5
    xorps  %xmm6, %xmm6
    ucomisd %xmm6, %xmm5
    ja     .Lno_monotonic
    movsd  %xmm2, %xmm14
    movsd  %xmm2, %xmm13
.Lno_monotonic:

    /* Apply min density/pressure */
    /* density indices 0, pressure index 4 */
    /* For right */
    if (rcx == 0) { /* density */
        movsd  %xmm14, %xmm5
        maxsd  0x108(%rsp), %xmm5   /* smalldens */
        movsd  %xmm5, %xmm14
    }
    if (rcx == 4) { /* pressure */
        movsd  %xmm14, %xmm5
        maxsd  0x110(%rsp), %xmm5   /* smallpres */
        movsd  %xmm5, %xmm14
    }
    /* For left */
    if (rcx == 0) {
        movsd  %xmm13, %xmm5
        maxsd  0x108(%rsp), %xmm5
        movsd  %xmm5, %xmm13
    }
    if (rcx == 4) {
        movsd  %xmm13, %xmm5
        maxsd  0x110(%rsp), %xmm5
        movsd  %xmm5, %xmm13
    }

    /* Store right_state[i][var] and left_state[i][var] */
    mov    0x130(%rsp), %rdx
    mov    %r11, %rax
    imul   $7, %rax
    add    %rcx, %rax
    movsd  %xmm14, (%rdx,%rax,8)

    mov    0x138(%rsp), %rdx
    movsd  %xmm13, (%rdx,%rax,8)

    inc    %ecx
    jmp    .Lrecon_var
.Lrecon_var_done:
    inc    %r11
    jmp    .Lrecon_loop
.Lrecon_done:

    /* ---------------- Step 3: Riemann solver + Step 4: viscosity ---------------- */
    mov    %r15, %rax               /* n+1 faces */
    xor    %r11d, %r11d             /* face f = 0..n */
.Lface_loop:
    cmp    %r15, %r11
    jge    .Lface_done

    /* Left state = right_state[f-1], right state = left_state[f] */
    /* For f=0: left from cell -1 = right_state[0], right = left_state[0]? Actually face f between f-1 and f => left state from cell f-1, right from cell f */
    /* For f: left = right_state[f], right = left_state[f+1] (because cell indices shift) */
    /* We'll use: left_cell = f-1 => index in array = f (since array index = c+1), right_cell = f => index = f+1 */
    mov    %r11, %rax               /* f */
    mov    %rax, %rbx               /* left_cell_index = f */
    lea    1(%rax), %rcx            /* right_cell_index = f+1 */

    mov    0x130(%rsp), %rdx
    imul   $7, %rbx, %rbx
    lea    (%rdx,%rbx,8), %rdx      /* ptr to left_state (right_state[f]) */
    mov    0x138(%rsp), %rsi
    imul   $7, %rcx, %rcx
    lea    (%rsi,%rcx,8), %rcx      /* ptr to right_state (left_state[f+1]) */

    /* Load 7 doubles from each */
    xor    %eax, %eax
.Lload_states:
    cmp    $7, %eax
    jge    .Lstates_loaded
    movsd  (%rdx,%rax,8), %xmm0     /* left[var] */
    movsd  (%rcx,%rax,8), %xmm1     /* right[var] */
    /* Store in local array */
    movsd  %xmm0, 0x180(%rsp,%rax,8)
    movsd  %xmm1, 0x1a0(%rsp,%rax,8)
    inc    %eax
    jmp    .Lload_states
.Lstates_loaded:

    /* Check if min density/pressure < tiny => zero flux */
    movsd  0x180(%rsp), %xmm0       /* rhoL */
    movsd  0x1a0(%rsp), %xmm1       /* rhoR */
    minsd  %xmm1, %xmm0
    movsd  0x184(%rsp), %xmm2       /* pL (offset 4) */
    movsd  0x1a4(%rsp), %xmm3       /* pR */
    minsd  %xmm3, %xmm2
    minsd  %xmm2, %xmm0             /* min of all */
    movsd  0x100(%rsp), %xmm1       /* tiny */
    ucomisd %xmm1, %xmm0
    jb     .Lzero_flux

    /* Compute sound speeds */
    /* cL = sqrt(gammaL * pL / rhoL) */
    movsd  0x188(%rsp), %xmm0       /* gammaL */
    mulsd  0x184(%rsp), %xmm0       /* gammaL*pL */
    divsd  0x180(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0             /* cL */
    movsd  %xmm0, 0x1c0(%rsp)

    /* cR */
    movsd  0x1a8(%rsp), %xmm0       /* gammaR */
    mulsd  0x1a4(%rsp), %xmm0
    divsd  0x1a0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd  %xmm0, 0x1c8(%rsp)

    /* Conserved vectors */
    /* Left: rho, rhou, rhov, rhow, E = 0.5*rho*(u^2+v^2+w^2) + eint */
    /* we have in 0x180: rho, u, v, w, p, gamma, eint */
    movsd  0x180(%rsp), %xmm0       /* rhoL */
    movsd  0x188(%rsp), %xmm1       /* uL */
    movsd  0x190(%rsp), %xmm2       /* vL */
    movsd  0x198(%rsp), %xmm3       /* wL */
    movsd  0x1a0(%rsp), %xmm4       /* rhoR */
    movsd  0x1a8(%rsp), %xmm5       /* uR */
    movsd  0x1b0(%rsp), %xmm6       /* vR */
    movsd  0x1b8(%rsp), %xmm7       /* wR */

    /* Store conserved left: [0]=rhoL, [1]=rhoL*uL, [2]=rhoL*vL, [3]=rhoL*wL, [4]=0.5*rhoL*(uL^2+vL^2+wL^2)+eintL */
    movsd  %xmm0, 0x1d0(%rsp)
    movsd  %xmm0, %xmm8
    mulsd  %xmm1, %xmm8             /* rhoL*uL */
    movsd  %xmm8, 0x1d8(%rsp)
    movsd  %xmm0, %xmm8
    mulsd  %xmm2, %xmm8
    movsd  %xmm8, 0x1e0(%rsp)
    movsd  %xmm0, %xmm8
    mulsd  %xmm3, %xmm8
    movsd  %xmm8, 0x1e8(%rsp)
    movsd  %xmm1, %xmm8
    mulsd  %xmm1, %xmm8
    movsd  %xmm2, %xmm9
    mulsd  %xmm2, %xmm9
    addsd  %xmm9, %xmm8
    movsd  %xmm3, %xmm9
    mulsd  %xmm3, %xmm9
    addsd  %xmm9, %xmm8
    movsd  .Lc05(%rip), %xmm9
    mulsd  %xmm9, %xmm8
    mulsd  %xmm0, %xmm8             /* 0.5*rhoL*(...) */
    addsd  0x198(%rsp), %xmm8       /* + eintL */
    movsd  %xmm8, 0x1f0(%rsp)

    /* Same for right */
    movsd  %xmm4, 0x200(%rsp)
    movsd  %xmm4, %xmm8
    mulsd  %xmm5, %xmm8
    movsd  %xmm8, 0x208(%rsp)
    movsd  %xmm4, %xmm8
    mulsd  %xmm6, %xmm8
    movsd  %xmm8, 0x210(%rsp)
    movsd  %xmm4, %xmm8
    mulsd  %xmm7, %xmm8
    movsd  %xmm8, 0x218(%rsp)
    movsd  %xmm5, %xmm8
    mulsd  %xmm5, %xmm8
    movsd  %xmm6, %xmm9
    mulsd  %xmm6, %xmm9
    addsd  %xmm9, %xmm8
    movsd  %xmm7, %xmm9
    mulsd  %xmm7, %xmm9
    addsd  %xmm9, %xmm8
    movsd  .Lc05(%rip), %xmm9
    mulsd  %xmm9, %xmm8
    mulsd  %xmm4, %xmm8
    addsd  0x1b8(%rsp), %xmm8
    movsd  %xmm8, 0x220(%rsp)

    /* Physical fluxes */
    /* Left flux: F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u) */
    movsd  0x1d8(%rsp), %xmm0       /* rhoL*uL */
    movsd  0x1d0(%rsp), %xmm1
    mulsd  0x188(%rsp), %xmm1
    mulsd  0x188(%rsp), %xmm1       /* rhoL*uL^2 */
    addsd  0x184(%rsp), %xmm1       /* +pL */
    movsd  0x1d0(%rsp), %xmm2
    mulsd  0x188(%rsp), %xmm2
    mulsd  0x190(%rsp), %xmm2       /* rhoL*uL*vL */
    movsd  0x1d0(%rsp), %xmm3
    mulsd  0x188(%rsp), %xmm3
    mulsd  0x198(%rsp), %xmm3       /* rhoL*uL*wL */
    movsd  0x1f0(%rsp), %xmm4
    addsd  0x184(%rsp), %xmm4       /* E_L + pL */
    mulsd  0x188(%rsp), %xmm4       /* *(uL) */

    /* Store left physical flux */
    movsd  %xmm0, 0x230(%rsp)
    movsd  %xmm1, 0x238(%rsp)
    movsd  %xmm2, 0x240(%rsp)
    movsd  %xmm3, 0x248(%rsp)
    movsd  %xmm4, 0x250(%rsp)

    /* Right physical flux */
    movsd  0x208(%rsp), %xmm0       /* rhoR*uR */
    movsd  0x200(%rsp), %xmm1
    mulsd  0x1a8(%rsp), %xmm1
    mulsd  0x1a8(%rsp), %xmm1
    addsd  0x1a4(%rsp), %xmm1
    movsd  0x200(%rsp), %xmm2
    mulsd  0x1a8(%rsp), %xmm2
    mulsd  0x1b0(%rsp), %xmm2
    movsd  0x200(%rsp), %xmm3
    mulsd  0x1a8(%rsp), %xmm3
    mulsd  0x1b8(%rsp), %xmm3
    movsd  0x220(%rsp), %xmm4
    addsd  0x1a4(%rsp), %xmm4
    mulsd  0x1a8(%rsp), %xmm4

    movsd  %xmm0, 0x260(%rsp)
    movsd  %xmm1, 0x268(%rsp)
    movsd  %xmm2, 0x270(%rsp)
    movsd  %xmm3, 0x278(%rsp)
    movsd  %xmm4, 0x280(%rsp)

    /* Wave speeds */
    movsd  0x188(%rsp), %xmm0       /* uL */
    subsd  0x1c0(%rsp), %xmm0       /* uL - cL */
    movsd  0x1a8(%rsp), %xmm1
    subsd  0x1c8(%rsp), %xmm1
    minsd  %xmm1, %xmm0             /* SL = min(uL-cL, uR-cR) */
    movsd  %xmm0, 0x288(%rsp)

    movsd  0x188(%rsp), %xmm0
    addsd  0x1c0(%rsp), %xmm0
    movsd  0x1a8(%rsp), %xmm1
    addsd  0x1c8(%rsp), %xmm1
    maxsd  %xmm1, %xmm0             /* SR = max(uL+cL, uR+cR) */
    movsd  %xmm0, 0x290(%rsp)

    /* Decide scheme */
    mov    %r14d, %eax
    test   %eax, %eax
    je     .Lnon_hybrid

    /* Hybrid mode: check shock flags */
    /* shock is array length n+2: shock[i+1] for cell i (c = f-1 and f) */
    mov    %r11, %rax               /* f */
    mov    (%rbx,%rax,8), %rcx      /* shock[f-1+1] = shock[f] */
    lea    1(%rax), %rdx
    mov    (%rbx,%rdx,8), %rdx      /* shock[f+1] */
    or     %rcx, %rdx
    test   %rdx, %rdx
    jne    .Luse_hybrid

    /* No shock -> use non-hybrid */
    jmp    .Lnon_hybrid

.Luse_hybrid:
    /* SL > 0 => left flux, SR < 0 => right flux, else HLLC */
    movsd  0x288(%rsp), %xmm0
    xorps  %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja     .Luse_left_flux
    movsd  0x290(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb     .Luse_right_flux
    jmp    .Lhllc

.Lnon_hybrid:
    /* SL >= 0 => left, SR < 0 => right, else HLLC contact */
    movsd  0x288(%rsp), %xmm0
    xorps  %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae    .Luse_left_flux
    movsd  0x290(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb     .Luse_right_flux
    jmp    .Lhllc_contact

.Luse_left_flux:
    /* flux = left physical flux */
    mov    0x230(%rsp), %rax
    mov    %rax, 0x2a0(%rsp)
    mov    0x238(%rsp), %rax
    mov    %rax, 0x2a8(%rsp)
    mov    0x240(%rsp), %rax
    mov    %rax, 0x2b0(%rsp)
    mov    0x248(%rsp), %rax
    mov    %rax, 0x2b8(%rsp)
    mov    0x250(%rsp), %rax
    mov    %rax, 0x2c0(%rsp)
    jmp    .Lflux_done

.Luse_right_flux:
    mov    0x260(%rsp), %rax
    mov    %rax, 0x2a0(%rsp)
    mov    0x268(%rsp), %rax
    mov    %rax, 0x2a8(%rsp)
    mov    0x270(%rsp), %rax
    mov    %rax, 0x2b0(%rsp)
    mov    0x278(%rsp), %rax
    mov    %rax, 0x2b8(%rsp)
    mov    0x280(%rsp), %rax
    mov    %rax, 0x2c0(%rsp)
    jmp    .Lflux_done

.Lhllc_contact:
    /* Compute mL = rhoL*(SL-uL), mR = rhoR*(SR-uR) */
    movsd  0x288(%rsp), %xmm0
    subsd  0x188(%rsp), %xmm0
    mulsd  0x180(%rsp), %xmm0       /* mL */
    movsd  0x290(%rsp), %xmm1
    subsd  0x1a8(%rsp), %xmm1
    mulsd  0x1a0(%rsp), %xmm1       /* mR */

    /* qs = (mR*uR - mL*uL + pL - pR) / (mR - mL) */
    movsd  %xmm1, %xmm2
    mulsd  0x1a8(%rsp), %xmm2       /* mR*uR */
    movsd  %xmm0, %xmm3
    mulsd  0x188(%rsp), %xmm3       /* mL*uL */
    subsd  %xmm3, %xmm2
    addsd  0x184(%rsp), %xmm2       /* +pL */
    subsd  0x1a4(%rsp), %xmm2       /* -pR */
    movsd  %xmm1, %xmm3
    subsd  %xmm0, %xmm3             /* mR-mL */
    divsd  %xmm3, %xmm2             /* qs */
    movsd  %xmm2, 0x2c8(%rsp)

    /* ps = mL*(qs-uL)+pL */
    movsd  %xmm2, %xmm3
    subsd  0x188(%rsp), %xmm3
    mulsd  %xmm0, %xmm3
    addsd  0x184(%rsp), %xmm3
    movsd  %xmm3, 0x2d0(%rsp)

    /* if qs >= 0 use left with S=SL, else right with S=SR */
    xorps  %xmm4, %xmm4
    ucomisd %xmm4, %xmm2
    jb     .Luse_right_side

    /* Left side: S=SL */
    movsd  0x288(%rsp), %xmm5       /* S */
    movsd  0x188(%rsp), %xmm6       /* uL */
    movsd  %xmm5, %xmm7
    subsd  %xmm6, %xmm7             /* k = S-uL */
    movsd  %xmm5, %xmm8
    subsd  0x2c8(%rsp), %xmm8       /* d = S-qs */
    movsd  %xmm7, %xmm9
    divsd  %xmm8, %xmm9             /* k/d */
    /* star[0] = rhoL * k/d */
    movsd  0x180(%rsp), %xmm10
    mulsd  %xmm9, %xmm10
    movsd  %xmm10, 0x2e0(%rsp)      /* star0 */
    /* star[1] = rhoL * k/d * qs */
    movsd  %xmm10, %xmm11
    mulsd  0x2c8(%rsp), %xmm11
    movsd  %xmm11, 0x2e8(%rsp)
    /* star[2] = rhoL * k/d * vL */
    movsd  %xmm10, %xmm11
    mulsd  0x190(%rsp), %xmm11
    movsd  %xmm11, 0x2f0(%rsp)
    /* star[3] = rhoL * k/d * wL */
    movsd  %xmm10, %xmm11
    mulsd  0x198(%rsp), %xmm11
    movsd  %xmm11, 0x2f8(%rsp)
    /* star[4] = (E_L*k + ps*qs - pL*uL)/d */
    movsd  0x1f0(%rsp), %xmm11
    mulsd  %xmm7, %xmm11            /* E_L*k */
    movsd  0x2d0(%rsp), %xmm12
    mulsd  0x2c8(%rsp), %xmm12      /* ps*qs */
    addsd  %xmm12, %xmm11
    movsd  0x184(%rsp), %xmm12
    mulsd  0x188(%rsp), %xmm12      /* pL*uL */
    subsd  %xmm12, %xmm11
    divsd  %xmm8, %xmm11
    movsd  %xmm11, 0x300(%rsp)

    /* flux = F_L + S*(star - U_L) */
    movsd  0x230(%rsp), %xmm0
    movsd  0x2e0(%rsp), %xmm1
    subsd  0x1d0(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2a0(%rsp)
    movsd  0x238(%rsp), %xmm0
    movsd  0x2e8(%rsp), %xmm1
    subsd  0x1d8(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2a8(%rsp)
    movsd  0x240(%rsp), %xmm0
    movsd  0x2f0(%rsp), %xmm1
    subsd  0x1e0(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2b0(%rsp)
    movsd  0x248(%rsp), %xmm0
    movsd  0x2f8(%rsp), %xmm1
    subsd  0x1e8(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2b8(%rsp)
    movsd  0x250(%rsp), %xmm0
    movsd  0x300(%rsp), %xmm1
    subsd  0x1f0(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2c0(%rsp)
    jmp    .Lflux_done

.Luse_right_side:
    movsd  0x290(%rsp), %xmm5       /* S=SR */
    movsd  0x1a8(%rsp), %xmm6       /* uR */
    movsd  %xmm5, %xmm7
    subsd  %xmm6, %xmm7             /* k = SR-uR */
    movsd  %xmm5, %xmm8
    subsd  0x2c8(%rsp), %xmm8       /* d = SR-qs */
    movsd  %xmm7, %xmm9
    divsd  %xmm8, %xmm9             /* k/d */
    movsd  0x1a0(%rsp), %xmm10
    mulsd  %xmm9, %xmm10
    movsd  %xmm10, 0x2e0(%rsp)
    movsd  %xmm10, %xmm11
    mulsd  0x2c8(%rsp), %xmm11
    movsd  %xmm11, 0x2e8(%rsp)
    movsd  %xmm10, %xmm11
    mulsd  0x1b0(%rsp), %xmm11
    movsd  %xmm11, 0x2f0(%rsp)
    movsd  %xmm10, %xmm11
    mulsd  0x1b8(%rsp), %xmm11
    movsd  %xmm11, 0x2f8(%rsp)
    movsd  0x220(%rsp), %xmm11
    mulsd  %xmm7, %xmm11
    movsd  0x2d0(%rsp), %xmm12
    mulsd  0x2c8(%rsp), %xmm12
    addsd  %xmm12, %xmm11
    movsd  0x1a4(%rsp), %xmm12
    mulsd  0x1a8(%rsp), %xmm12
    subsd  %xmm12, %xmm11
    divsd  %xmm8, %xmm11
    movsd  %xmm11, 0x300(%rsp)

    movsd  0x260(%rsp), %xmm0
    movsd  0x2e0(%rsp), %xmm1
    subsd  0x200(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2a0(%rsp)
    movsd  0x268(%rsp), %xmm0
    movsd  0x2e8(%rsp), %xmm1
    subsd  0x208(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2a8(%rsp)
    movsd  0x270(%rsp), %xmm0
    movsd  0x2f0(%rsp), %xmm1
    subsd  0x210(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2b0(%rsp)
    movsd  0x278(%rsp), %xmm0
    movsd  0x2f8(%rsp), %xmm1
    subsd  0x218(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2b8(%rsp)
    movsd  0x280(%rsp), %xmm0
    movsd  0x300(%rsp), %xmm1
    subsd  0x220(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2c0(%rsp)
    jmp    .Lflux_done

.Lhllc:
    /* HLLC equation with SL, SR */
    movsd  0x288(%rsp), %xmm0       /* SL */
    movsd  0x290(%rsp), %xmm1       /* SR */
    movsd  0x230(%rsp), %xmm2       /* F_L0 */
    movsd  0x260(%rsp), %xmm3       /* F_R0 */
    movsd  0x1d0(%rsp), %xmm4       /* U_L0 */
    movsd  0x200(%rsp), %xmm5       /* U_R0 */
    /* F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    movsd  %xmm1, %xmm6
    mulsd  %xmm2, %xmm6             /* SR*F_L */
    movsd  %xmm0, %xmm7
    mulsd  %xmm3, %xmm7             /* SL*F_R */
    subsd  %xmm7, %xmm6
    movsd  %xmm1, %xmm7
    mulsd  %xmm0, %xmm7             /* SR*SL */
    movsd  %xmm5, %xmm8
    subsd  %xmm4, %xmm8             /* U_R - U_L */
    mulsd  %xmm7, %xmm8
    addsd  %xmm8, %xmm6
    movsd  %xmm1, %xmm7
    subsd  %xmm0, %xmm7             /* SR-SL */
    divsd  %xmm7, %xmm6
    movsd  %xmm6, 0x2a0(%rsp)

    /* Repeat for components 1-4 */
    movsd  0x238(%rsp), %xmm2
    movsd  0x268(%rsp), %xmm3
    movsd  0x1d8(%rsp), %xmm4
    movsd  0x208(%rsp), %xmm5
    movsd  %xmm1, %xmm6
    mulsd  %xmm2, %xmm6
    movsd  %xmm0, %xmm7
    mulsd  %xmm3, %xmm7
    subsd  %xmm7, %xmm6
    movsd  %xmm1, %xmm7
    mulsd  %xmm0, %xmm7
    movsd  %xmm5, %xmm8
    subsd  %xmm4, %xmm8
    mulsd  %xmm7, %xmm8
    addsd  %xmm8, %xmm6
    movsd  %xmm1, %xmm7
    subsd  %xmm0, %xmm7
    divsd  %xmm7, %xmm6
    movsd  %xmm6, 0x2a8(%rsp)

    movsd  0x240(%rsp), %xmm2
    movsd  0x270(%rsp), %xmm3
    movsd  0x1e0(%rsp), %xmm4
    movsd  0x210(%rsp), %xmm5
    movsd  %xmm1, %xmm6
    mulsd  %xmm2, %xmm6
    movsd  %xmm0, %xmm7
    mulsd  %xmm3, %xmm7
    subsd  %xmm7, %xmm6
    movsd  %xmm1, %xmm7
    mulsd  %xmm0, %xmm7
    movsd  %xmm5, %xmm8
    subsd  %xmm4, %xmm8
    mulsd  %xmm7, %xmm8
    addsd  %xmm8, %xmm6
    movsd  %xmm1, %xmm7
    subsd  %xmm0, %xmm7
    divsd  %xmm7, %xmm6
    movsd  %xmm6, 0x2b0(%rsp)

    movsd  0x248(%rsp), %xmm2
    movsd  0x278(%rsp), %xmm3
    movsd  0x1e8(%rsp), %xmm4
    movsd  0x218(%rsp), %xmm5
    movsd  %xmm1, %xmm6
    mulsd  %xmm2, %xmm6
    movsd  %xmm0, %xmm7
    mulsd  %xmm3, %xmm7
    subsd  %xmm7, %xmm6
    movsd  %xmm1, %xmm7
    mulsd  %xmm0, %xmm7
    movsd  %xmm5, %xmm8
    subsd  %xmm4, %xmm8
    mulsd  %xmm7, %xmm8
    addsd  %xmm8, %xmm6
    movsd  %xmm1, %xmm7
    subsd  %xmm0, %xmm7
    divsd  %xmm7, %xmm6
    movsd  %xmm6, 0x2b8(%rsp)

    movsd  0x250(%rsp), %xmm2
    movsd  0x280(%rsp), %xmm3
    movsd  0x1f0(%rsp), %xmm4
    movsd  0x220(%rsp), %xmm5
    movsd  %xmm1, %xmm6
    mulsd  %xmm2, %xmm6
    movsd  %xmm0, %xmm7
    mulsd  %xmm3, %xmm7
    subsd  %xmm7, %xmm6
    movsd  %xmm1, %xmm7
    mulsd  %xmm0, %xmm7
    movsd  %xmm5, %xmm8
    subsd  %xmm4, %xmm8
    mulsd  %xmm7, %xmm8
    addsd  %xmm8, %xmm6
    movsd  %xmm1, %xmm7
    subsd  %xmm0, %xmm7
    divsd  %xmm7, %xmm6
    movsd  %xmm6, 0x2c0(%rsp)
    jmp    .Lflux_done

.Lzero_flux:
    xor    %eax, %eax
    mov    %rax, 0x2a0(%rsp)
    mov    %rax, 0x2a8(%rsp)
    mov    %rax, 0x2b0(%rsp)
    mov    %rax, 0x2b8(%rsp)
    mov    %rax, 0x2c0(%rsp)

.Lflux_done:
    /* Step 4: viscosity */
    movsd  0x118(%rsp), %xmm0       /* cvisc */
    ucomisd .Lc0(%rip), %xmm0
    je     .Lno_visc

    /* Get cell values: A = cell f-1, B = cell f */
    /* A index = f-1, B index = f */
    mov    %r11, %rax
    lea    -1(%rax), %rcx           /* f-1 */
    add    $3, %rcx
    imul   $7, %rcx, %rcx
    mov    %r12, %rdx
    /* Load A: rho, u, v, w, eint */
    movsd  (%rdx,%rcx,8), %xmm1     /* rhoA */
    movsd  1*8(%rdx,%rcx,8), %xmm2  /* uA */
    movsd  2*8(%rdx,%rcx,8), %xmm3  /* vA */
    movsd  3*8(%rdx,%rcx,8), %xmm4  /* wA */
    movsd  6*8(%rdx,%rcx,8), %xmm5  /* eintA */

    lea    3(%rax), %rcx
    imul   $7, %rcx, %rcx
    movsd  (%rdx,%rcx,8), %xmm6     /* rhoB */
    movsd  1*8(%rdx,%rcx,8), %xmm7  /* uB */
    movsd  2*8(%rdx,%rcx,8), %xmm8  /* vB */
    movsd  3*8(%rdx,%rcx,8), %xmm9  /* wB */
    movsd  6*8(%rdx,%rcx,8), %xmm10 /* eintB */

    /* nu = cvisc * max(uA-uB, 0) */
    movsd  %xmm2, %xmm11
    subsd  %xmm7, %xmm11
    xorps  %xmm12, %xmm12
    maxsd  %xmm12, %xmm11
    mulsd  %xmm0, %xmm11            /* nu */

    /* Add nu * (U_A - U_B) to flux components */
    /* U_A = [rhoA, rhoA*uA, rhoA*vA, rhoA*wA, 0.5*rhoA*(uA^2+vA^2+wA^2)+eintA] */
    /* U_B similarly */
    /* Compute components */
    movsd  %xmm1, %xmm13
    subsd  %xmm6, %xmm13
    mulsd  %xmm11, %xmm13
    addsd  0x2a0(%rsp), %xmm13
    movsd  %xmm13, 0x2a0(%rsp)

    movsd  %xmm1, %xmm13
    mulsd  %xmm2, %xmm13
    movsd  %xmm6, %xmm14
    mulsd  %xmm7, %xmm14
    subsd  %xmm14, %xmm13
    mulsd  %xmm11, %xmm13
    addsd  0x2a8(%rsp), %xmm13
    movsd  %xmm13, 0x2a8(%rsp)

    movsd  %xmm1, %xmm13
    mulsd  %xmm3, %xmm13
    movsd  %xmm6, %xmm14
    mulsd  %xmm8, %xmm14
    subsd  %xmm14, %xmm13
    mulsd  %xmm11, %xmm13
    addsd  0x2b0(%rsp), %xmm13
    movsd  %xmm13, 0x2b0(%rsp)

    movsd  %xmm1, %xmm13
    mulsd  %xmm4, %xmm13
    movsd  %xmm6, %xmm14
    mulsd  %xmm9, %xmm14
    subsd  %xmm14, %xmm13
    mulsd  %xmm11, %xmm13
    addsd  0x2b8(%rsp), %xmm13
    movsd  %xmm13, 0x2b8(%rsp)

    /* Energy: 0.5*rhoA*(uA^2+vA^2+wA^2)+eintA - same for B */
    movsd  %xmm2, %xmm13
    mulsd  %xmm2, %xmm13
    movsd  %xmm3, %xmm14
    mulsd  %xmm3, %xmm14
    addsd  %xmm14, %xmm13
    movsd  %xmm4, %xmm14
    mulsd  %xmm4, %xmm14
    addsd  %xmm14, %xmm13
    movsd  .Lc05(%rip), %xmm14
    mulsd  %xmm14, %xmm13
    mulsd  %xmm1, %xmm13
    addsd  %xmm5, %xmm13            /* EA */

    movsd  %xmm7, %xmm14
    mulsd  %xmm7, %xmm14
    movsd  %xmm8, %xmm15
    mulsd  %xmm8, %xmm15
    addsd  %xmm15, %xmm14
    movsd  %xmm9, %xmm15
    mulsd  %xmm9, %xmm15
    addsd  %xmm15, %xmm14
    movsd  .Lc05(%rip), %xmm15
    mulsd  %xmm15, %xmm14
    mulsd  %xmm6, %xmm14
    addsd  %xmm10, %xmm14           /* EB */

    movsd  %xmm13, %xmm15
    subsd  %xmm14, %xmm15
    mulsd  %xmm11, %xmm15
    addsd  0x2c0(%rsp), %xmm15
    movsd  %xmm15, 0x2c0(%rsp)

.Lno_visc:

    /* Write flux to output */
    mov    0x120(%rsp), %rax        /* flux pointer */
    mov    %r11, %rcx
    imul   $5, %rcx, %rcx
    lea    (%rax,%rcx,8), %rcx
    mov    0x2a0(%rsp), %rdx
    mov    %rdx, 0(%rcx)
    mov    0x2a8(%rsp), %rdx
    mov    %rdx, 8(%rcx)
    mov    0x2b0(%rsp), %rdx
    mov    %rdx, 16(%rcx)
    mov    0x2b8(%rsp), %rdx
    mov    %rdx, 24(%rcx)
    mov    0x2c0(%rsp), %rdx
    mov    %rdx, 32(%rcx)

    inc    %r11
    jmp    .Lface_loop
.Lface_done:

    /* Restore stack */
    mov    %rbp, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
