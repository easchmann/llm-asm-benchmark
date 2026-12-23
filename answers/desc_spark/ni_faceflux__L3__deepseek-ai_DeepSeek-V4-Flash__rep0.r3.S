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

ni_faceflux:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $0x300, %rsp

    /* Save arguments */
    mov    %rdi, %r13               /* n */
    mov    %rsi, %r12               /* q */
    mov    %rdx, %rbx               /* shock */
    mov    %ecx, %r14d              /* hybrid */
    movsd  %xmm0, 0x100(%rsp)       /* tiny */
    movsd  %xmm1, 0x108(%rsp)       /* smalldens */
    movsd  16(%rbp), %xmm0
    movsd  %xmm0, 0x110(%rsp)       /* smallpres */
    movsd  24(%rbp), %xmm0
    movsd  %xmm0, 0x118(%rsp)       /* cvisc */
    mov    32(%rbp), %rax
    mov    %rax, 0x120(%rsp)        /* flux */

    /* Precompute sizes */
    lea    1(%r13), %r15            /* n+1 */
    lea    2(%r13), %r14            /* n+2 */

    /* Allocate arrays at fixed offsets in stack frame */
    /* coeff: array of (n+2) doubles */
    mov    %r14, %rax
    imul   $8, %rax
    lea    0x128(%rsp), %rcx
    add    %rax, %rcx
    and    $-32, %rcx
    mov    %rcx, 0x128(%rsp)        /* coeff pointer */
    
    /* right_state: array of (n+1)*7 doubles */
    mov    %r15, %rax
    imul   $56, %rax
    lea    0x128(%rsp), %rcx
    add    %rax, %rcx
    and    $-32, %rcx
    mov    %rcx, 0x130(%rsp)        /* right_state pointer */
    
    /* left_state: array of (n+1)*7 doubles */
    mov    %r15, %rax
    imul   $56, %rax
    lea    0x128(%rsp), %rcx
    add    %rax, %rcx
    and    $-32, %rcx
    mov    %rcx, 0x138(%rsp)        /* left_state pointer */

    /* Save key pointers in dedicated slots */
    mov    %r13, 0x140(%rsp)        /* n */
    mov    %r15, 0x148(%rsp)        /* n+1 */
    mov    %r14, 0x150(%rsp)        /* n+2 */

    /* ---------------- Step 1: Flattening ---------------- */
    xor    %r11d, %r11d             /* i = 0..n+1 (c = -1+i) */
.Lflatten_loop:
    cmp    %r14, %r11
    jge    .Lflatten_done

    lea    -1(%r11), %rax           /* c = -1+i */

    /* Compute d = p_{c+1} - p_{c-1} */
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
    movsd  %xmm2, %xmm3
    mov    %xmm3, %rax
    btr    $63, %rax
    mov    %rax, %xmm3

    /* denominator = |p_{c+2} - p_{c-2}|, but at least 1e-99 */
    lea    2(%rax), %rcx
    add    $3, %rcx
    imul   $7, %rcx, %rcx
    movsd  (%r12,%rcx,8), %xmm4     /* p_{c+2} */
    lea    -2(%rax), %rcx
    add    $3, %rcx
    imul   $7, %rcx, %rcx
    movsd  (%r12,%rcx,8), %xmm5     /* p_{c-2} */
    subsd  %xmm5, %xmm4             /* diff */
    movsd  %xmm4, %rax
    btr    $63, %rax
    mov    %rax, %xmm4
    movsd  .L1e_minus99(%rip), %xmm6
    maxsd  %xmm6, %xmm4             /* denom >= 1e-99 */

    /* b = |d| / denom */
    divsd  %xmm4, %xmm3             /* b */

    /* z = d / (gamma * p_c) */
    lea    0(%rax), %rcx
    add    $3, %rcx
    imul   $7, %rcx, %rcx
    movsd  (%r12,%rcx,8), %xmm4     /* p_c */
    movsd  5*8(%r12,%rcx,8), %xmm5  /* gamma */
    mulsd  %xmm4, %xmm5             /* gamma*p_c */
    divsd  %xmm5, %xmm2             /* z = d/(gamma*p_c) */

    /* Check monotonicity: if u_{c+1} >= u_c then coeff=1 */
    lea    1(%rax), %rcx
    add    $3, %rcx
    imul   $7, %rcx, %rcx
    movsd  (%r12,%rcx,8), %xmm4     /* u_{c+1} */
    lea    0(%rax), %rcx
    add    $3, %rcx
    imul   $7, %rcx, %rcx
    movsd  (%r12,%rcx,8), %xmm5     /* u_c */
    ucomisd %xmm4, %xmm5
    jbe    .Lflatten_coeff1

    /* u_{c+1} < u_c: compute coefficient */
    /* term1 = max(0, min(1, (0.85 - b)/0.10)) */
    movsd  .Lc085(%rip), %xmm1
    subsd  %xmm3, %xmm1
    movsd  .Lc010(%rip), %xmm6
    divsd  %xmm6, %xmm1
    xorps  %xmm6, %xmm6
    maxsd  %xmm6, %xmm1
    movsd  .Lc1(%rip), %xmm6
    minsd  %xmm6, %xmm1

    /* term2 = max(0, min(1, (0.75 - z)/0.50)) */
    movsd  .Lc075(%rip), %xmm3
    subsd  %xmm2, %xmm3
    movsd  .Lc050(%rip), %xmm2
    divsd  %xmm2, %xmm3
    xorps  %xmm2, %xmm2
    maxsd  %xmm2, %xmm3
    movsd  .Lc1(%rip), %xmm2
    minsd  %xmm2, %xmm3

    /* coeff = min(1, max(term1, term2)) */
    maxsd  %xmm1, %xmm3
    movsd  .Lc1(%rip), %xmm2
    minsd  %xmm2, %xmm3
    mov    0x128(%rsp), %rcx
    movsd  %xmm3, (%rcx,%r11,8)     /* store in coeff array */
    jmp    .Lflatten_inc

.Lflatten_coeff1:
    movsd  .Lc1(%rip), %xmm0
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
    movsd  (%rcx,%r11,8), %xmm15    /* coeff */

    /* For each of 7 variables */
    xor    %ecx, %ecx
.Lrecon_var:
    cmp    $7, %ecx
    jge    .Lrecon_var_done

    /* Load s0..s4: cell c-2 .. c+2 */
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

    lea    0(%rax), %rdx
    add    $3, %rdx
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
    movsd  %xmm5, 0x158(%rsp)

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd  %xmm1, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm3, %xmm5             /* s1-2s2+s3 */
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
    movsd  %xmm5, 0x160(%rsp)

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd  %xmm2, %xmm5
    movsd  %xmm3, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm4, %xmm5             /* s2-2s3+s4 */
    mulsd  %xmm5, %xmm5
    movsd  .L13_12(%rip), %xmm6
    mulsd  %xmm6, %xmm5
    movsd  %xmm5, %xmm7

    movsd  %xmm2, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm5
    addsd  %xmm2, %xmm5             /* 3*s2 */
    movsd  %xmm3, %xmm6
    addsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm4, %xmm5             /* 3s2-4s3+s4 */
    mulsd  %xmm5, %xmm5
    movsd  .L0_25(%rip), %xmm6
    mulsd  %xmm6, %xmm5
    addsd  %xmm7, %xmm5             /* b3 */
    movsd  %xmm5, 0x168(%rsp)

    /* tau = |b1 - b3| */
    movsd  0x158(%rsp), %xmm5
    subsd  0x168(%rsp), %xmm5
    mov    %xmm5, %rax
    btr    $63, %rax
    mov    %rax, %xmm5
    movsd  %xmm5, 0x170(%rsp)

    /* c1,c2,c3 */
    movsd  .L1e_minus36(%rip), %xmm5
    addsd  0x158(%rsp), %xmm5
    movsd  0x170(%rsp), %xmm6
    divsd  %xmm5, %xmm6
    addsd  .Lc1(%rip), %xmm6
    movsd  %xmm6, 0x178(%rsp)       /* c1 */

    movsd  .L1e_minus36(%rip), %xmm5
    addsd  0x160(%rsp), %xmm5
    movsd  0x170(%rsp), %xmm6
    divsd  %xmm5, %xmm6
    addsd  .Lc1(%rip), %xmm6
    movsd  %xmm6, 0x180(%rsp)       /* c2 */

    movsd  .L1e_minus36(%rip), %xmm5
    addsd  0x168(%rsp), %xmm5
    movsd  0x170(%rsp), %xmm6
    divsd  %xmm5, %xmm6
    addsd  .Lc1(%rip), %xmm6
    movsd  %xmm6, 0x188(%rsp)       /* c3 */

    /* Right face reconstruction */
    movsd  0x178(%rsp), %xmm5
    mulsd  .Lc01(%rip), %xmm5       /* 0.1*c1 */
    movsd  0x180(%rsp), %xmm6
    mulsd  .Lc06(%rip), %xmm6       /* 0.6*c2 */
    movsd  0x188(%rsp), %xmm7
    mulsd  .Lc03(%rip), %xmm7       /* 0.3*c3 */
    movsd  %xmm5, %xmm8
    addsd  %xmm6, %xmm8
    addsd  %xmm7, %xmm8             /* Wr */

    /* term1 = (2s0-7s1+11s2)/6 * 0.1*c1 */
    movsd  %xmm0, %xmm9
    addsd  %xmm0, %xmm9             /* 2s0 */
    movsd  %xmm1, %xmm10
    mulsd  .L7(%rip), %xmm10
    subsd  %xmm10, %xmm9
    movsd  %xmm2, %xmm10
    mulsd  .L11(%rip), %xmm10
    addsd  %xmm10, %xmm9
    divsd  .L6(%rip), %xmm9
    mulsd  %xmm5, %xmm9
    movsd  %xmm9, %xmm11

    /* term2 = (-s1+5s2+2s3)/6 * 0.6*c2 */
    movsd  %xmm1, %xmm9
    xorps  %xmm10, %xmm10
    subsd  %xmm9, %xmm10            /* -s1 */
    movsd  %xmm2, %xmm9
    mulsd  .L5(%rip), %xmm9
    addsd  %xmm9, %xmm10
    movsd  %xmm3, %xmm9
    addsd  %xmm9, %xmm9
    addsd  %xmm9, %xmm10
    divsd  .L6(%rip), %xmm10
    mulsd  %xmm6, %xmm10
    addsd  %xmm10, %xmm11

    /* term3 = (2s2+5s3-s4)/6 * 0.3*c3 */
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

    /* Mix with cell value */
    movsd  %xmm15, %xmm5
    movsd  %xmm11, %xmm6
    mulsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm7
    subsd  %xmm5, %xmm7
    movsd  %xmm7, %xmm8
    mulsd  %xmm2, %xmm8
    addsd  %xmm6, %xmm8
    movsd  %xmm8, %xmm14            /* right_val */

    /* Left face reconstruction */
    movsd  0x178(%rsp), %xmm5
    mulsd  .Lc03(%rip), %xmm5       /* 0.3*c1 */
    movsd  0x180(%rsp), %xmm6
    mulsd  .Lc06(%rip), %xmm6       /* 0.6*c2 */
    movsd  0x188(%rsp), %xmm7
    mulsd  .Lc01(%rip), %xmm7       /* 0.1*c3 */
    movsd  %xmm5, %xmm8
    addsd  %xmm6, %xmm8
    addsd  %xmm7, %xmm8             /* Wl */

    /* term1 = (-s0+5s1+2s2)/6 * 0.3*c1 */
    movsd  %xmm0, %xmm9
    xorps  %xmm10, %xmm10
    subsd  %xmm9, %xmm10            /* -s0 */
    movsd  %xmm1, %xmm9
    mulsd  .L5(%rip), %xmm9
    addsd  %xmm9, %xmm10
    movsd  %xmm2, %xmm9
    addsd  %xmm9, %xmm9
    addsd  %xmm9, %xmm10
    divsd  .L6(%rip), %xmm10
    mulsd  %xmm5, %xmm10
    movsd  %xmm10, %xmm11

    /* term2 = (2s1+5s2-s3)/6 * 0.6*c2 */
    movsd  %xmm1, %xmm9
    addsd  %xmm9, %xmm9
    movsd  %xmm2, %xmm10
    mulsd  .L5(%rip), %xmm10
    addsd  %xmm10, %xmm9
    subsd  %xmm3, %xmm9
    divsd  .L6(%rip), %xmm9
    mulsd  %xmm6, %xmm9
    addsd  %xmm9, %xmm11

    /* term3 = (11s2-7s3+2s4)/6 * 0.1*c3 */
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

    /* Mix with cell value */
    movsd  %xmm15, %xmm5
    movsd  %xmm11, %xmm6
    mulsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm7
    subsd  %xmm5, %xmm7
    movsd  %xmm7, %xmm8
    mulsd  %xmm2, %xmm8
    addsd  %xmm6, %xmm8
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
    mov    %ecx, %edx
    test   %edx, %edx
    jne    .Lskip_right_density
    movsd  0x108(%rsp), %xmm5
    maxsd  %xmm5, %xmm14
    jmp    .Lcheck_right_pressure
.Lskip_right_density:
    cmp    $4, %edx
    jne    .Lcheck_left_density
    movsd  0x110(%rsp), %xmm5
    maxsd  %xmm5, %xmm14
    jmp    .Lcheck_left_density
.Lcheck_right_pressure:
    cmp    $4, %edx
    jne    .Lcheck_left_density
    movsd  0x110(%rsp), %xmm5
    maxsd  %xmm5, %xmm14
.Lcheck_left_density:
    test   %edx, %edx
    jne    .Lskip_left_density
    movsd  0x108(%rsp), %xmm5
    maxsd  %xmm5, %xmm13
.Lskip_left_density:
    cmp    $4, %edx
    jne    .Lstore_states
    movsd  0x110(%rsp), %xmm5
    maxsd  %xmm5, %xmm13

.Lstore_states:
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
    xor    %r11d, %r11d             /* face f = 0..n */
.Lface_loop:
    cmp    %r15, %r11
    jge    .Lface_done

    /* Left state = right_state[f], right state = left_state[f+1] */
    mov    %r11, %rcx               /* f */
    mov    %rcx, %rdx
    imul   $7, %rdx, %rdx
    mov    0x130(%rsp), %r8
    lea    (%r8,%rdx,8), %rdx       /* ptr to left_state */

    lea    1(%rcx), %rsi
    imul   $7, %rsi, %rsi
    mov    0x138(%rsp), %r8
    lea    (%r8,%rsi,8), %rsi       /* ptr to right_state */

    /* Load 7 doubles from each */
    xor    %eax, %eax
.Lload_states:
    cmp    $7, %eax
    jge    .Lstates_loaded
    movsd  (%rdx,%rax,8), %xmm0
    movsd  (%rsi,%rax,8), %xmm1
    movsd  %xmm0, 0x190(%rsp,%rax,8)
    movsd  %xmm1, 0x1b0(%rsp,%rax,8)
    inc    %eax
    jmp    .Lload_states
.Lstates_loaded:

    /* Check if min density/pressure < tiny => zero flux */
    movsd  0x190(%rsp), %xmm0       /* rhoL */
    movsd  0x1b0(%rsp), %xmm1       /* rhoR */
    minsd  %xmm1, %xmm0
    movsd  0x194(%rsp), %xmm2       /* pL */
    movsd  0x1b4(%rsp), %xmm3       /* pR */
    minsd  %xmm3, %xmm2
    minsd  %xmm2, %xmm0
    movsd  0x100(%rsp), %xmm1       /* tiny */
    ucomisd %xmm1, %xmm0
    jb     .Lzero_flux

    /* Compute sound speeds */
    movsd  0x198(%rsp), %xmm0       /* gammaL */
    mulsd  0x194(%rsp), %xmm0
    divsd  0x190(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd  %xmm0, 0x1d0(%rsp)

    movsd  0x1b8(%rsp), %xmm0       /* gammaR */
    mulsd  0x1b4(%rsp), %xmm0
    divsd  0x1b0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd  %xmm0, 0x1d8(%rsp)

    /* Held in registers for later */
    /* 0x190 = rhoL, 0x198 = uL, 0x1a0 = vL, 0x1a8 = wL */
    /* 0x194 = pL, 0x1b0 = rhoR, 0x1b8 = uR, 0x1c0 = vR, 0x1c8 = wR */
    /* 0x1b4 = pR */

    /* Conserved vectors: U_L */
    movsd  0x190(%rsp), %xmm0       /* rhoL */
    movsd  %xmm0, 0x1e0(%rsp)       /* U_L[0] */
    movsd  %xmm0, %xmm1
    mulsd  0x198(%rsp), %xmm1
    movsd  %xmm1, 0x1e8(%rsp)       /* U_L[1] */
    movsd  %xmm0, %xmm1
    mulsd  0x1a0(%rsp), %xmm1
    movsd  %xmm1, 0x1f0(%rsp)       /* U_L[2] */
    movsd  %xmm0, %xmm1
    mulsd  0x1a8(%rsp), %xmm1
    movsd  %xmm1, 0x1f8(%rsp)       /* U_L[3] */
    movsd  0x198(%rsp), %xmm1
    mulsd  %xmm1, %xmm1
    movsd  0x1a0(%rsp), %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm1
    movsd  0x1a8(%rsp), %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm1
    movsd  .Lc05(%rip), %xmm2
    mulsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  0x1a8(%rsp), %xmm1       /* + internal energy */
    /* Wait, internal energy is at q index 6 for cell */
    /* Since we loaded 7 states, internal energy for L is at q[7*(c+3)+6] */
    /* We only saved 0-6 above; let's load internal energy from original q */
    mov    %r11, %rax
    lea    -1(%rax), %rcx
    add    $3, %rcx
    imul   $7, %rcx, %rcx
    movsd  6*8(%r12,%rcx,8), %xmm2  /* eint_L */
    addsd  %xmm2, %xmm1
    movsd  %xmm1, 0x200(%rsp)       /* U_L[4] */

    /* U_R */
    movsd  0x1b0(%rsp), %xmm0       /* rhoR */
    movsd  %xmm0, 0x208(%rsp)       /* U_R[0] */
    movsd  %xmm0, %xmm1
    mulsd  0x1b8(%rsp), %xmm1
    movsd  %xmm1, 0x210(%rsp)       /* U_R[1] */
    movsd  %xmm0, %xmm1
    mulsd  0x1c0(%rsp), %xmm1
    movsd  %xmm1, 0x218(%rsp)       /* U_R[2] */
    movsd  %xmm0, %xmm1
    mulsd  0x1c8(%rsp), %xmm1
    movsd  %xmm1, 0x220(%rsp)       /* U_R[3] */
    movsd  0x1b8(%rsp), %xmm1
    mulsd  %xmm1, %xmm1
    movsd  0x1c0(%rsp), %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm1
    movsd  0x1c8(%rsp), %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm1
    movsd  .Lc05(%rip), %xmm2
    mulsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    mov    %r11, %rax
    lea    0(%rax), %rcx
    add    $3, %rcx
    imul   $7, %rcx, %rcx
    movsd  6*8(%r12,%rcx,8), %xmm2  /* eint_R */
    addsd  %xmm2, %xmm1
    movsd  %xmm1, 0x228(%rsp)       /* U_R[4] */

    /* Physical fluxes: FL = U_L * uL, with pressure added to momentum and energy */
    movsd  0x1e0(%rsp), %xmm0
    mulsd  0x198(%rsp), %xmm0
    movsd  %xmm0, 0x230(%rsp)       /* FL[0] */

    movsd  0x1e8(%rsp), %xmm0
    mulsd  0x198(%rsp), %xmm0
    addsd  0x194(%rsp), %xmm0
    movsd  %xmm0, 0x238(%rsp)       /* FL[1] */

    movsd  0x1f0(%rsp), %xmm0
    mulsd  0x198(%rsp), %xmm0
    movsd  %xmm0, 0x240(%rsp)       /* FL[2] */

    movsd  0x1f8(%rsp), %xmm0
    mulsd  0x198(%rsp), %xmm0
    movsd  %xmm0, 0x248(%rsp)       /* FL[3] */

    movsd  0x200(%rsp), %xmm0
    addsd  0x194(%rsp), %xmm0
    mulsd  0x198(%rsp), %xmm0
    movsd  %xmm0, 0x250(%rsp)       /* FL[4] */

    /* FR = U_R * uR, with pressure added */
    movsd  0x208(%rsp), %xmm0
    mulsd  0x1b8(%rsp), %xmm0
    movsd  %xmm0, 0x258(%rsp)       /* FR[0] */

    movsd  0x210(%rsp), %xmm0
    mulsd  0x1b8(%rsp), %xmm0
    addsd  0x1b4(%rsp), %xmm0
    movsd  %xmm0, 0x260(%rsp)       /* FR[1] */

    movsd  0x218(%rsp), %xmm0
    mulsd  0x1b8(%rsp), %xmm0
    movsd  %xmm0, 0x268(%rsp)       /* FR[2] */

    movsd  0x220(%rsp), %xmm0
    mulsd  0x1b8(%rsp), %xmm0
    movsd  %xmm0, 0x270(%rsp)       /* FR[3] */

    movsd  0x228(%rsp), %xmm0
    addsd  0x1b4(%rsp), %xmm0
    mulsd  0x1b8(%rsp), %xmm0
    movsd  %xmm0, 0x278(%rsp)       /* FR[4] */

    /* Davis wave speeds */
    movsd  0x198(%rsp), %xmm0       /* uL */
    subsd  0x1d0(%rsp), %xmm0
    movsd  0x1b8(%rsp), %xmm1       /* uR */
    subsd  0x1d8(%rsp), %xmm1
    minsd  %xmm1, %xmm0
    movsd  %xmm0, 0x280(%rsp)       /* SL */

    movsd  0x198(%rsp), %xmm0
    addsd  0x1d0(%rsp), %xmm0
    movsd  0x1b8(%rsp), %xmm1
    addsd  0x1d8(%rsp), %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, 0x288(%rsp)       /* SR */

    /* Branch for scheme choice */
    mov    %r14d, %eax
    test   %eax, %eax
    je     .Lnon_hybrid

    /* Hybrid mode: check shock flags */
    mov    %r11, %rax
    mov    (%rbx,%rax,8), %rcx      /* shock[f] */
    lea    1(%rax), %rdx
    mov    (%rbx,%rdx,8), %rdx      /* shock[f+1] */
    or     %rcx, %rdx
    test   %rdx, %rdx
    jne    .Luse_hybrid

    jmp    .Lnon_hybrid

.Luse_hybrid:
    movsd  0x280(%rsp), %xmm0
    xorps  %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja     .Luse_left_flux
    movsd  0x288(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb     .Luse_right_flux
    jmp    .Lhllc

.Lnon_hybrid:
    movsd  0x280(%rsp), %xmm0
    xorps  %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae    .Luse_left_flux
    movsd  0x288(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb     .Luse_right_flux
    jmp    .Lhllc_contact

.Luse_left_flux:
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
    mov    0x258(%rsp), %rax
    mov    %rax, 0x2a0(%rsp)
    mov    0x260(%rsp), %rax
    mov    %rax, 0x2a8(%rsp)
    mov    0x268(%rsp), %rax
    mov    %rax, 0x2b0(%rsp)
    mov    0x270(%rsp), %rax
    mov    %rax, 0x2b8(%rsp)
    mov    0x278(%rsp), %rax
    mov    %rax, 0x2c0(%rsp)
    jmp    .Lflux_done

.Lhllc_contact:
    /* mL = rhoL*(SL-uL), mR = rhoR*(SR-uR) */
    movsd  0x280(%rsp), %xmm0
    subsd  0x198(%rsp), %xmm0
    mulsd  0x190(%rsp), %xmm0       /* mL */
    movsd  %xmm0, 0x290(%rsp)
    movsd  0x288(%rsp), %xmm1
    subsd  0x1b8(%rsp), %xmm1
    mulsd  0x1b0(%rsp), %xmm1       /* mR */
    movsd  %xmm1, 0x298(%rsp)

    /* qs = (mR*uR - mL*uL + pL - pR) / (mR - mL) */
    movsd  %xmm1, %xmm2
    mulsd  0x1b8(%rsp), %xmm2
    movsd  %xmm0, %xmm3
    mulsd  0x198(%rsp), %xmm3
    subsd  %xmm3, %xmm2
    addsd  0x194(%rsp), %xmm2
    subsd  0x1b4(%rsp), %xmm2
    movsd  %xmm1, %xmm3
    subsd  %xmm0, %xmm3
    divsd  %xmm3, %xmm2
    movsd  %xmm2, 0x2c8(%rsp)       /* qs */

    /* ps = mL*(qs-uL) + pL */
    movsd  %xmm2, %xmm3
    subsd  0x198(%rsp), %xmm3
    mulsd  %xmm0, %xmm3
    addsd  0x194(%rsp), %xmm3
    movsd  %xmm3, 0x2d0(%rsp)       /* ps */

    /* Choose side */
    xorps  %xmm4, %xmm4
    ucomisd %xmm4, %xmm2
    jb     .Luse_right_side

    /* Left side with S = SL */
    movsd  0x280(%rsp), %xmm5       /* S */
    movsd  0x198(%rsp), %xmm6       /* uL */
    movsd  %xmm5, %xmm7
    subsd  %xmm6, %xmm7             /* k = S-uL */
    movsd  %xmm5, %xmm8
    subsd  0x2c8(%rsp), %xmm8       /* d = S-qs */
    movsd  %xmm7, %xmm9
    divsd  %xmm8, %xmm9
    movsd  0x190(%rsp), %xmm10      /* rhoL */
    mulsd  %xmm9, %xmm10            /* rho* */
    movsd  %xmm10, 0x2e0(%rsp)      /* rho* */
    movsd  %xmm10, %xmm11
    mulsd  0x2c8(%rsp), %xmm11
    movsd  %xmm11, 0x2e8(%rsp)      /* rho* qs */
    movsd  %xmm10, %xmm11
    mulsd  0x1a0(%rsp), %xmm11
    movsd  %xmm11, 0x2f0(%rsp)      /* rho* vL */
    movsd  %xmm10, %xmm11
    mulsd  0x1a8(%rsp), %xmm11
    movsd  %xmm11, 0x2f8(%rsp)      /* rho* wL */
    movsd  0x200(%rsp), %xmm11      /* energy_L */
    mulsd  %xmm7, %xmm11            /* energy_L * k */
    movsd  0x2d0(%rsp), %xmm12      /* ps */
    mulsd  0x2c8(%rsp), %xmm12      /* ps*qs */
    addsd  %xmm12, %xmm11
    movsd  0x194(%rsp), %xmm12      /* pL */
    mulsd  0x198(%rsp), %xmm12      /* pL*uL */
    subsd  %xmm12, %xmm11
    divsd  %xmm8, %xmm11
    movsd  %xmm11, 0x300(%rsp)      /* E* */

    /* Flux = FL + S*(U* - U_L) */
    movsd  0x230(%rsp), %xmm0
    movsd  0x2e0(%rsp), %xmm1
    subsd  0x1e0(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2a0(%rsp)

    movsd  0x238(%rsp), %xmm0
    movsd  0x2e8(%rsp), %xmm1
    subsd  0x1e8(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2a8(%rsp)

    movsd  0x240(%rsp), %xmm0
    movsd  0x2f0(%rsp), %xmm1
    subsd  0x1f0(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2b0(%rsp)

    movsd  0x248(%rsp), %xmm0
    movsd  0x2f8(%rsp), %xmm1
    subsd  0x1f8(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2b8(%rsp)

    movsd  0x250(%rsp), %xmm0
    movsd  0x300(%rsp), %xmm1
    subsd  0x200(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2c0(%rsp)
    jmp    .Lflux_done

.Luse_right_side:
    /* Right side with S = SR */
    movsd  0x288(%rsp), %xmm5       /* S */
    movsd  0x1b8(%rsp), %xmm6       /* uR */
    movsd  %xmm5, %xmm7
    subsd  %xmm6, %xmm7             /* k = S-uR */
    movsd  %xmm5, %xmm8
    subsd  0x2c8(%rsp), %xmm8       /* d = S-qs */
    movsd  %xmm7, %xmm9
    divsd  %xmm8, %xmm9
    movsd  0x1b0(%rsp), %xmm10      /* rhoR */
    mulsd  %xmm9, %xmm10            /* rho* */
    movsd  %xmm10, 0x2e0(%rsp)
    movsd  %xmm10, %xmm11
    mulsd  0x2c8(%rsp), %xmm11
    movsd  %xmm11, 0x2e8(%rsp)
    movsd  %xmm10, %xmm11
    mulsd  0x1c0(%rsp), %xmm11
    movsd  %xmm11, 0x2f0(%rsp)
    movsd  %xmm10, %xmm11
    mulsd  0x1c8(%rsp), %xmm11
    movsd  %xmm11, 0x2f8(%rsp)
    movsd  0x228(%rsp), %xmm11      /* energy_R */
    mulsd  %xmm7, %xmm11
    movsd  0x2d0(%rsp), %xmm12
    mulsd  0x2c8(%rsp), %xmm12
    addsd  %xmm12, %xmm11
    movsd  0x1b4(%rsp), %xmm12
    mulsd  0x1b8(%rsp), %xmm12
    subsd  %xmm12, %xmm11
    divsd  %xmm8, %xmm11
    movsd  %xmm11, 0x300(%rsp)

    /* Flux = FR + S*(U* - U_R) */
    movsd  0x258(%rsp), %xmm0
    movsd  0x2e0(%rsp), %xmm1
    subsd  0x208(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2a0(%rsp)

    movsd  0x260(%rsp), %xmm0
    movsd  0x2e8(%rsp), %xmm1
    subsd  0x210(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2a8(%rsp)

    movsd  0x268(%rsp), %xmm0
    movsd  0x2f0(%rsp), %xmm1
    subsd  0x218(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2b0(%rsp)

    movsd  0x270(%rsp), %xmm0
    movsd  0x2f8(%rsp), %xmm1
    subsd  0x220(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2b8(%rsp)

    movsd  0x278(%rsp), %xmm0
    movsd  0x300(%rsp), %xmm1
    subsd  0x228(%rsp), %xmm1
    mulsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, 0x2c0(%rsp)
    jmp    .Lflux_done

.Lhllc:
    /* HLL flux: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd  0x280(%rsp), %xmm0       /* SL */
    movsd  0x288(%rsp), %xmm1       /* SR */

    movsd  0x230(%rsp), %xmm2       /* FL[0] */
    movsd  0x258(%rsp), %xmm3       /* FR[0] */
    movsd  0x1e0(%rsp), %xmm4       /* UL[0] */
    movsd  0x208(%rsp), %xmm5       /* UR[0] */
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
    movsd  %xmm6, 0x2a0(%rsp)

    movsd  0x238(%rsp), %xmm2
    movsd  0x260(%rsp), %xmm3
    movsd  0x1e8(%rsp), %xmm4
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
    movsd  %xmm6, 0x2a8(%rsp)

    movsd  0x240(%rsp), %xmm2
    movsd  0x268(%rsp), %xmm3
    movsd  0x1f0(%rsp), %xmm4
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
    movsd  %xmm6, 0x2b0(%rsp)

    movsd  0x248(%rsp), %xmm2
    movsd  0x270(%rsp), %xmm3
    movsd  0x1f8(%rsp), %xmm4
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
    movsd  %xmm6, 0x2b8(%rsp)

    movsd  0x250(%rsp), %xmm2
    movsd  0x278(%rsp), %xmm3
    movsd  0x200(%rsp), %xmm4
    movsd  0x228(%rsp), %xmm5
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
    mov    %r11, %rax
    lea    -1(%rax), %rcx
    add    $3, %rcx
    imul   $7, %rcx, %rcx
    movsd  (%r12,%rcx,8), %xmm1     /* rhoA */
    movsd  1*8(%r12,%rcx,8), %xmm2  /* uA */
    movsd  2*8(%r12,%rcx,8), %xmm3  /* vA */
    movsd  3*8(%r12,%rcx,8), %xmm4  /* wA */
    movsd  6*8(%r12,%rcx,8), %xmm5  /* eintA */

    lea    0(%rax), %rcx
    add    $3, %rcx
    imul   $7, %rcx, %rcx
    movsd  (%r12,%rcx,8), %xmm6     /* rhoB */
    movsd  1*8(%r12,%rcx,8), %xmm7  /* uB */
    movsd  2*8(%r12,%rcx,8), %xmm8  /* vB */
    movsd  3*8(%r12,%rcx,8), %xmm9  /* wB */
    movsd  6*8(%r12,%rcx,8), %xmm10 /* eintB */

    /* nu = cvisc * max(uA-uB, 0) */
    movsd  %xmm2, %xmm11
    subsd  %xmm7, %xmm11
    xorps  %xmm12, %xmm12
    maxsd  %xmm12, %xmm11
    mulsd  %xmm0, %xmm11
    movsd  %xmm11, 0x2d8(%rsp)      /* nu */

    /* Add nu * (U_A - U_B) to flux */
    movsd  %xmm1, %xmm13
    subsd  %xmm6, %xmm13
    mulsd  %xmm11, %xmm13
    add    %rsp, %rax
    movsd  0x2a0(%rsp), %xmm14
    addsd  %xmm13, %xmm14
    movsd  %xmm14, 0x2a0(%rsp)

    movsd  %xmm1, %xmm13
    mulsd  %xmm2, %xmm13
    movsd  %xmm6, %xmm14
    mulsd  %xmm7, %xmm14
    subsd  %xmm14, %xmm13
    mulsd  %xmm11, %xmm13
    movsd  0x2a8(%rsp), %xmm14
    addsd  %xmm13, %xmm14
    movsd  %xmm14, 0x2a8(%rsp)

    movsd  %xmm1, %xmm13
    mulsd  %xmm3, %xmm13
    movsd  %xmm6, %xmm14
    mulsd  %xmm8, %xmm14
    subsd  %xmm14, %xmm13
    mulsd  %xmm11, %xmm13
    movsd  0x2b0(%rsp), %xmm14
    addsd  %xmm13, %xmm14
    movsd  %xmm14, 0x2b0(%rsp)

    movsd  %xmm1, %xmm13
    mulsd  %xmm4, %xmm13
    movsd  %xmm6, %xmm14
    mulsd  %xmm9, %xmm14
    subsd  %xmm14, %xmm13
    mulsd  %xmm11, %xmm13
    movsd  0x2b8(%rsp), %xmm14
    addsd  %xmm13, %xmm14
    movsd  %xmm14, 0x2b8(%rsp)

    /* Energy */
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
    addsd  %xmm5, %xmm13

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
    addsd  %xmm10, %xmm14

    movsd  %xmm13, %xmm15
    subsd  %xmm14, %xmm15
    mulsd  %xmm11, %xmm15
    movsd  0x2c0(%rsp), %xmm14
    addsd  %xmm15, %xmm14
    movsd  %xmm14, 0x2c0(%rsp)

.Lno_visc:

    /* Write flux to output */
    mov    0x120(%rsp), %rax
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

    /* Epilogue */
    mov    %rbp, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
