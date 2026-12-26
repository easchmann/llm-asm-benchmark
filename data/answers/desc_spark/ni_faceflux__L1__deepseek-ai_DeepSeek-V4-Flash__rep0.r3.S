; x86-64 implementation of ni_faceflux
; System V calling convention
; Arguments:
;   rdi = n
;   rsi = q
;   rdx = shock
;   rcx = hybrid
;   xmm0 = tiny
;   xmm1 = smalldens
;   xmm2 = smallpres
;   xmm3 = cvisc
;   r8  = flux

    .text
    .globl ni_faceflux

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $512, %rsp

    ; Save arguments
    movq    %rdi, -8(%rbp)      ; n
    movq    %rsi, -16(%rbp)     ; q
    movq    %rdx, -24(%rbp)     ; shock
    movq    %rcx, -32(%rbp)     ; hybrid
    movq    %r8, -40(%rbp)      ; flux
    vmovsd  %xmm0, -48(%rbp)    ; tiny
    vmovsd  %xmm1, -56(%rbp)    ; smalldens
    vmovsd  %xmm2, -64(%rbp)    ; smallpres
    vmovsd  %xmm3, -72(%rbp)    ; cvisc

    ; m = n+2 (cells -1 to n)
    movq    -8(%rbp), %rax
    addq    $2, %rax
    movq    %rax, -80(%rbp)

    ; Stack layout:
    ; flat[m], left[m*7], right[m*7]
    movq    %rsp, %r9
    movq    %r9, -96(%rbp)      ; flat_base

    ; flat_size = m*8
    movq    -80(%rbp), %rax
    shlq    $3, %rax
    movq    %rax, -104(%rbp)

    ; left/right size = m*56
    movq    -80(%rbp), %rax
    imulq   $56, %rax, %rax
    movq    %rax, -112(%rbp)

    ; left_base = flat_base + flat_size
    movq    -96(%rbp), %rax
    addq    -104(%rbp), %rax
    movq    %rax, -120(%rbp)

    ; right_base = left_base + left_size
    movq    -120(%rbp), %rax
    addq    -112(%rbp), %rax
    movq    %rax, -128(%rbp)

    ; ============ STEP 1: Flattening coefficients ============
    xorq    %r10, %r10
flatten_loop:
    movq    -80(%rbp), %rax
    cmpq    %rax, %r10
    jge     flatten_done

    leaq    -1(%r10), %r11      ; c = -1..n

    ; d1 = |p[c+1] - p[c-1]|
    leaq    4(%r11), %rax
    imulq   $7, %rax
    addq    $4, %rax
    movq    -16(%rbp), %rdx
    vmovsd  (%rdx,%rax,8), %xmm0

    leaq    2(%r11), %rax
    imulq   $7, %rax
    addq    $4, %rax
    vmovsd  (%rdx,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vandpd  .Labs_mask(%rip), %xmm0, %xmm0

    ; d2 = |p[c+2] - p[c-2]|
    leaq    5(%r11), %rax
    imulq   $7, %rax
    addq    $4, %rax
    vmovsd  (%rdx,%rax,8), %xmm1
    leaq    1(%r11), %rax
    imulq   $7, %rax
    addq    $4, %rax
    vmovsd  (%rdx,%rax,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vandpd  .Labs_mask(%rip), %xmm1, %xmm1

    ; b = d1 / max(d2, 1e-99)
    vmovsd  .L1e99(%rip), %xmm2
    vmaxsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm3

    ; z = d1 / (gamma[c] * p[c])
    leaq    3(%r11), %rax
    imulq   $7, %rax
    addq    $5, %rax
    vmovsd  (%rdx,%rax,8), %xmm1
    addq    $-1, %rax
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm4

    ; a = max(0, min(1, (0.85 - b)/0.10))
    vmovsd  .L0p85(%rip), %xmm1
    vsubsd  %xmm3, %xmm1, %xmm1
    vdivsd  .L0p1(%rip), %xmm1, %xmm1
    vmovsd  .L1p0(%rip), %xmm2
    vminsd  %xmm2, %xmm1, %xmm1
    vxorps  %xmm5, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm1, %xmm1

    ; g = 1
    vmovsd  .L1p0(%rip), %xmm6

    ; if u[c+1] < u[c]
    leaq    4(%r11), %rax
    imulq   $7, %rax
    addq    $1, %rax
    vmovsd  (%rdx,%rax,8), %xmm2
    leaq    3(%r11), %rax
    imulq   $7, %rax
    addq    $1, %rax
    vmovsd  (%rdx,%rax,8), %xmm3
    vcomisd %xmm3, %xmm2
    jae     .Lskip_g_update

    vmovsd  .L0p75(%rip), %xmm2
    vsubsd  %xmm4, %xmm2, %xmm2
    vdivsd  .L0p5(%rip), %xmm2, %xmm2
    vmovsd  .L1p0(%rip), %xmm3
    vminsd  %xmm3, %xmm2, %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm6
.Lskip_g_update:

    vmovsd  .L1p0(%rip), %xmm2
    vminsd  %xmm2, %xmm6, %xmm6

    movq    -96(%rbp), %rax
    vmovsd  %xmm6, (%rax,%r10,8)

    incq    %r10
    jmp     flatten_loop
flatten_done:

    ; ============ STEP 2: Face states ============
    xorq    %r10, %r10
face_loop:
    movq    -80(%rbp), %rax
    cmpq    %rax, %r10
    jge     face_done

    leaq    -1(%r10), %r11

    xorq    %r12, %r12
var_loop:
    cmpq    $7, %r12
    jge     var_done

    ; Load s0..s4 (cells c-2..c+2)
    leaq    1(%r11), %rax
    imulq   $7, %rax
    addq    %r12, %rax
    movq    -16(%rbp), %rdx
    vmovsd  (%rdx,%rax,8), %xmm0

    leaq    2(%r11), %rax
    imulq   $7, %rax
    addq    %r12, %rax
    vmovsd  (%rdx,%rax,8), %xmm1

    leaq    3(%r11), %rax
    imulq   $7, %rax
    addq    %r12, %rax
    vmovsd  (%rdx,%rax,8), %xmm2

    leaq    4(%r11), %rax
    imulq   $7, %rax
    addq    %r12, %rax
    vmovsd  (%rdx,%rax,8), %xmm3

    leaq    5(%r11), %rax
    imulq   $7, %rax
    addq    %r12, %rax
    vmovsd  (%rdx,%rax,8), %xmm4

    ; R1 = (2*s0 - 7*s1 + 11*s2)/6
    vmovsd  .L2p0(%rip), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  .L7p0(%rip), %xmm6
    vfnmaddsd %xmm6, %xmm1, %xmm5, %xmm5
    vmovsd  .L11p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm2, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -136(%rbp)

    ; R2 = (-s1 + 5*s2 + 2*s3)/6
    vxorps  %xmm5, %xmm5, %xmm5
    vsubsd  %xmm1, %xmm5, %xmm5
    vmovsd  .L5p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm2, %xmm5, %xmm5
    vmovsd  .L2p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm3, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -144(%rbp)

    ; R3 = (2*s2 + 5*s3 - s4)/6
    vmovsd  .L2p0(%rip), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  .L5p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm3, %xmm5, %xmm5
    vsubsd  %xmm4, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -152(%rbp)

    ; L1 = (-s0 + 5*s1 + 2*s2)/6
    vxorps  %xmm5, %xmm5, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vmovsd  .L5p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm1, %xmm5, %xmm5
    vmovsd  .L2p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm2, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -160(%rbp)

    ; L2 = (2*s1 + 5*s2 - s3)/6
    vmovsd  .L2p0(%rip), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  .L5p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm2, %xmm5, %xmm5
    vsubsd  %xmm3, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -168(%rbp)

    ; L3 = (11*s2 - 7*s3 + 2*s4)/6
    vmovsd  .L11p0(%rip), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  .L7p0(%rip), %xmm6
    vfnmaddsd %xmm6, %xmm3, %xmm5, %xmm5
    vmovsd  .L2p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm4, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -176(%rbp)

    ; Smoothness indicators b1, b2, b3
    ; b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    vmovsd  %xmm0, %xmm5
    vmovsd  .L2p0(%rip), %xmm6
    vfnmaddsd %xmm6, %xmm1, %xmm5, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmovsd  .L13div12(%rip), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm0, %xmm6
    vmovsd  .L4p0(%rip), %xmm7
    vfnmaddsd %xmm7, %xmm1, %xmm6, %xmm6
    vmovsd  .L3p0(%rip), %xmm7
    vfmaddsd %xmm7, %xmm2, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmovsd  .L0p25(%rip), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, -184(%rbp)

    ; b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    vmovsd  %xmm1, %xmm5
    vmovsd  .L2p0(%rip), %xmm6
    vfnmaddsd %xmm6, %xmm2, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmovsd  .L13div12(%rip), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm1, %xmm6
    vsubsd  %xmm3, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmovsd  .L0p25(%rip), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, -192(%rbp)

    ; b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    vmovsd  %xmm2, %xmm5
    vmovsd  .L2p0(%rip), %xmm6
    vfnmaddsd %xmm6, %xmm3, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmovsd  .L13div12(%rip), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vmovsd  .L3p0(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vmovsd  .L4p0(%rip), %xmm7
    vfnmaddsd %xmm7, %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmovsd  .L0p25(%rip), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, -200(%rbp)

    ; tau = |b1 - b3|
    vmovsd  -184(%rbp), %xmm5
    vmovsd  -200(%rbp), %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vandpd  .Labs_mask(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -208(%rbp)

    ; ck = 1 + tau/(bk + 1e-36)
    vmovsd  -184(%rbp), %xmm5
    vaddsd  .L1e36(%rip), %xmm5, %xmm5
    vmovsd  -208(%rbp), %xmm6
    vdivsd  %xmm5, %xmm6, %xmm6
    vmovsd  .L1p0(%rip), %xmm5
    vaddsd  %xmm6, %xmm5, %xmm6
    vmovsd  %xmm6, -216(%rbp)

    vmovsd  -192(%rbp), %xmm5
    vaddsd  .L1e36(%rip), %xmm5, %xmm5
    vmovsd  -208(%rbp), %xmm6
    vdivsd  %xmm5, %xmm6, %xmm6
    vmovsd  .L1p0(%rip), %xmm5
    vaddsd  %xmm6, %xmm5, %xmm6
    vmovsd  %xmm6, -224(%rbp)

    vmovsd  -200(%rbp), %xmm5
    vaddsd  .L1e36(%rip), %xmm5, %xmm5
    vmovsd  -208(%rbp), %xmm6
    vdivsd  %xmm5, %xmm6, %xmm6
    vmovsd  .L1p0(%rip), %xmm5
    vaddsd  %xmm6, %xmm5, %xmm6
    vmovsd  %xmm6, -232(%rbp)

    ; Right weights: (0.1,0.6,0.3)*c / sum
    vmovsd  .L0p1(%rip), %xmm5
    vmulsd  -216(%rbp), %xmm5, %xmm5
    vmovsd  .L0p6(%rip), %xmm6
    vmulsd  -224(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .L0p3(%rip), %xmm6
    vmulsd  -232(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, -240(%rbp)

    vmovsd  .L0p1(%rip), %xmm5
    vmulsd  -216(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -248(%rbp)

    vmovsd  .L0p6(%rip), %xmm5
    vmulsd  -224(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -256(%rbp)

    vmovsd  .L0p3(%rip), %xmm5
    vmulsd  -232(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -264(%rbp)

    ; r = w1*R1 + w2*R2 + w3*R3
    vmovsd  -248(%rbp), %xmm5
    vmulsd  -136(%rbp), %xmm5, %xmm5
    vmovsd  -256(%rbp), %xmm6
    vmulsd  -144(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  -264(%rbp), %xmm6
    vmulsd  -152(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, -272(%rbp)

    ; Left weights: (0.3,0.6,0.1)*c / sum
    vmovsd  .L0p3(%rip), %xmm5
    vmulsd  -216(%rbp), %xmm5, %xmm5
    vmovsd  .L0p6(%rip), %xmm6
    vmulsd  -224(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .L0p1(%rip), %xmm6
    vmulsd  -232(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, -240(%rbp)

    vmovsd  .L0p3(%rip), %xmm5
    vmulsd  -216(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -248(%rbp)

    vmovsd  .L0p6(%rip), %xmm5
    vmulsd  -224(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -256(%rbp)

    vmovsd  .L0p1(%rip), %xmm5
    vmulsd  -232(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -264(%rbp)

    ; l = w1*L1 + w2*L2 + w3*L3
    vmovsd  -248(%rbp), %xmm5
    vmulsd  -160(%rbp), %xmm5, %xmm5
    vmovsd  -256(%rbp), %xmm6
    vmulsd  -168(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  -264(%rbp), %xmm6
    vmulsd  -176(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, -280(%rbp)

    ; Flatten mixing
    movq    -96(%rbp), %rax
    vmovsd  (%rax,%r10,8), %xmm0
    vmovsd  .L1p0(%rip), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1

    leaq    3(%r11), %rax
    imulq   $7, %rax
    addq    %r12, %rax
    movq    -16(%rbp), %rdx
    vmovsd  (%rdx,%rax,8), %xmm3

    vmovsd  -280(%rbp), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, -280(%rbp)

    vmovsd  -272(%rbp), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, -272(%rbp)

    ; Monotonicity: if (r-s2)*(s2-l) <= 0 then l=r=s2
    vmovsd  -272(%rbp), %xmm0
    vsubsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm3, %xmm1
    vsubsd  -280(%rbp), %xmm1, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vxorps  %xmm1, %xmm1, %xmm1
    vcomisd %xmm0, %xmm1
    jg      .Lno_reset
    vmovsd  %xmm3, -272(%rbp)
    vmovsd  %xmm3, -280(%rbp)
.Lno_reset:

    ; Store left[c][k] and right[c][k]
    movq    -120(%rbp), %rax
    movq    %r10, %rcx
    imulq   $56, %rcx, %rcx
    addq    %rcx, %rax
    movq    %r12, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rax
    vmovsd  -280(%rbp), %xmm0
    vmovsd  %xmm0, (%rax)

    movq    -128(%rbp), %rax
    movq    %r10, %rcx
    imulq   $56, %rcx, %rcx
    addq    %rcx, %rax
    movq    %r12, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rax
    vmovsd  -272(%rbp), %xmm0
    vmovsd  %xmm0, (%rax)

    incq    %r12
    jmp     var_loop
var_done:

    ; Apply clamps: rho >= smalldens, p >= smallpres
    movq    -120(%rbp), %rax
    movq    %r10, %rcx
    imulq   $56, %rcx, %rcx
    addq    %rcx, %rax
    vmovsd  -56(%rbp), %xmm0
    vmovsd  (%rax), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    vmovsd  -64(%rbp), %xmm0
    vmovsd  32(%rax), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 32(%rax)

    movq    -128(%rbp), %rax
    movq    %r10, %rcx
    imulq   $56, %rcx, %rcx
    addq    %rcx, %rax
    vmovsd  -56(%rbp), %xmm0
    vmovsd  (%rax), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    vmovsd  -64(%rbp), %xmm0
    vmovsd  32(%rax), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 32(%rax)

    incq    %r10
    jmp     face_loop
face_done:

    ; ============ STEP 3: Riemann flux ============
    xorq    %r13, %r13
flux_loop:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r13
    jge     flux_done

    ; L = right[f-1], R = left[f]
    movq    -128(%rbp), %rax
    movq    %r13, %rcx
    imulq   $56, %rcx, %rcx
    addq    %rcx, %rax
    movq    %rax, %r14

    movq    -120(%rbp), %rax
    movq    %r13, %rcx
    incq    %rcx
    imulq   $56, %rcx, %rcx
    addq    %rcx, %rax
    movq    %rax, %r15

    vmovsd  (%r14), %xmm0
    vmovsd  8(%r14), %xmm1
    vmovsd  16(%r14), %xmm2
    vmovsd  24(%r14), %xmm3
    vmovsd  32(%r14), %xmm4
    vmovsd  40(%r14), %xmm5
    vmovsd  48(%r14), %xmm6

    vmovsd  (%r15), %xmm7
    vmovsd  8(%r15), %xmm8
    vmovsd  16(%r15), %xmm9
    vmovsd  24(%r15), %xmm10
    vmovsd  32(%r15), %xmm11
    vmovsd  40(%r15), %xmm12
    vmovsd  48(%r15), %xmm13

    ; Check tiny: if min(rho_L, rho_R, p_L, p_R) < tiny
    vmovsd  -48(%rbp), %xmm14
    vminpd  %xmm0, %xmm7, %xmm15
    vminpd  %xmm4, %xmm11, %xmm16
    vminpd  %xmm16, %xmm15, %xmm15
    vcomisd %xmm14, %xmm15
    jae     .Lnot_tiny

    ; Zero flux
    xorps   %xmm0, %xmm0
    movq    -40(%rbp), %rax
    movq    %r13, %rcx
    imulq   $40, %rcx, %rcx
    addq    %rcx, %rax
    vmovups %xmm0, (%rax)
    vmovups %xmm0, 16(%rax)
    vmovsd  %xmm0, 32(%rax)
    jmp     .Lflux_done_face

.Lnot_tiny:
    ; Compute sound speeds
    vmovsd  %xmm0, -288(%rbp)
    vmovsd  %xmm4, -296(%rbp)
    vmulsd  %xmm4, %xmm5, %xmm0
    vdivsd  -288(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, -304(%rbp)

    vmovsd  %xmm7, -288(%rbp)
    vmovsd  %xmm11, -296(%rbp)
    vmulsd  %xmm11, %xmm12, %xmm0
    vdivsd  -288(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, -312(%rbp)

    ; SL = min(u_L - c_L, u_R - c_R); SR = max(u_L+c_L, u_R+c_R)
    vmovsd  8(%r14), %xmm0
    vsubsd  -304(%rbp), %xmm0, %xmm0
    vmovsd  8(%r15), %xmm1
    vsubsd  -312(%rbp), %xmm1, %xmm1
    vminpd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -320(%rbp)

    vmovsd  8(%r14), %xmm0
    vaddsd  -304(%rbp), %xmm0, %xmm0
    vmovsd  8(%r15), %xmm1
    vaddsd  -312(%rbp), %xmm1, %xmm1
    vmaxpd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -336(%rbp)

    ; Build U_L and F_L
    vmovsd  (%r14), %xmm0
    vmovsd  8(%r14), %xmm1
    vmovsd  16(%r14), %xmm2
    vmovsd  24(%r14), %xmm3
    vmovsd  48(%r14), %xmm6

    vmovsd  %xmm0, -416(%rbp)
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, -408(%rbp)
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, -400(%rbp)
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, -392(%rbp)

    vmulsd  %xmm1, %xmm1, %xmm4
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  .L0p5(%rip), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, -384(%rbp)

    ; F_L = U_L * u_L, then F_L[1] += p_L, F_L[4] = (U_L[4]+p_L)*u_L
    vmovsd  -416(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -448(%rbp)
    vmovsd  -408(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%r14), %xmm0, %xmm0
    vmovsd  %xmm0, -440(%rbp)
    vmovsd  -400(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -432(%rbp)
    vmovsd  -392(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -424(%rbp)
    vmovsd  -384(%rbp), %xmm0
    vaddsd  32(%r14), %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -416(%rbp)

    ; Build U_R and F_R
    vmovsd  (%r15), %xmm0
    vmovsd  8(%r15), %xmm1
    vmovsd  16(%r15), %xmm2
    vmovsd  24(%r15), %xmm3
    vmovsd  48(%r15), %xmm6

    vmovsd  %xmm0, -352(%rbp)
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, -344(%rbp)
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, -336(%rbp)
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, -328(%rbp)

    vmulsd  %xmm1, %xmm1, %xmm4
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  .L0p5(%rip), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, -320(%rbp)

    vmovsd  -352(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -288(%rbp)
    vmovsd  -344(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%r15), %xmm0, %xmm0
    vmovsd  %xmm0, -280(%rbp)
    vmovsd  -336(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -272(%rbp)
    vmovsd  -328(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -264(%rbp)
    vmovsd  -320(%rbp), %xmm0
    vaddsd  32(%r15), %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -256(%rbp)

    ; Check hybrid
    movq    -32(%rbp), %rax
    testq   %rax, %rax
    je      .Lno_hybrid

    movq    -24(%rbp), %rdx
    movq    %r13, %rax
    movq    (%rdx,%rax,8), %rcx
    testq   %rcx, %rcx
    jne     .Ldo_hybrid
    movq    %r13, %rax
    incq    %rax
    movq    (%rdx,%rax,8), %rcx
    testq   %rcx, %rcx
    jne     .Ldo_hybrid
    jmp     .Lno_hybrid

.Ldo_hybrid:
    vmovsd  -320(%rbp), %xmm0
    vcomisd .Lzero(%rip), %xmm0
    jg      .Luse_FL
    vmovsd  -336(%rbp), %xmm0
    vcomisd .Lzero(%rip), %xmm0
    jl      .Luse_FR

    ; Hybrid flux: (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL)
    vmovsd  -336(%rbp), %xmm0
    vsubsd  -320(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -248(%rbp)

    vmovsd  -336(%rbp), %xmm0
    vmulsd  -448(%rbp), %xmm0, %xmm0
    vmovsd  -320(%rbp), %xmm1
    vmulsd  -288(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -336(%rbp), %xmm1
    vmulsd  -320(%rbp), %xmm1, %xmm1
    vmovsd  -352(%rbp), %xmm2
    vsubsd  (%r14), %xmm2, %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  -248(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -240(%rbp)

    vmovsd  -336(%rbp), %xmm0
    vmulsd  -440(%rbp), %xmm0, %xmm0
    vmovsd  -320(%rbp), %xmm1
    vmulsd  -280(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -336(%rbp), %xmm1
    vmulsd  -320(%rbp), %xmm1, %xmm1
    vmovsd  -344(%rbp), %xmm2
    vsubsd  8(%r14), %xmm2, %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  -248(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -232(%rbp)

    vmovsd  -336(%rbp), %xmm0
    vmulsd  -432(%rbp), %xmm0, %xmm0
    vmovsd  -320(%rbp), %xmm1
    vmulsd  -272(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -336(%rbp), %xmm1
    vmulsd  -320(%rbp), %xmm1, %xmm1
    vmovsd  -336(%rbp), %xmm2
    vsubsd  16(%r14), %xmm2, %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  -248(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -224(%rbp)

    vmovsd  -336(%rbp), %xmm0
    vmulsd  -424(%rbp), %xmm0, %xmm0
    vmovsd  -320(%rbp), %xmm1
    vmulsd  -264(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -336(%rbp), %xmm1
    vmulsd  -320(%rbp), %xmm1, %xmm1
    vmovsd  -328(%rbp), %xmm2
    vsubsd  24(%r14), %xmm2, %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  -248(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -216(%rbp)

    vmovsd  -336(%rbp), %xmm0
    vmulsd  -416(%rbp), %xmm0, %xmm0
    vmovsd  -320(%rbp), %xmm1
    vmulsd  -256(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -336(%rbp), %xmm1
    vmulsd  -320(%rbp), %xmm1, %xmm1
    vmovsd  -320(%rbp), %xmm2
    vsubsd  -384(%rbp), %xmm2, %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  -248(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -208(%rbp)
    jmp     .Lstore_flux

.Luse_FL:
    vmovsd  -448(%rbp), %xmm0
    vmovsd  %xmm0, -240(%rbp)
    vmovsd  -440(%rbp), %xmm0
    vmovsd  %xmm0, -232(%rbp)
    vmovsd  -432(%rbp), %xmm0
    vmovsd  %xmm0, -224(%rbp)
    vmovsd  -424(%rbp), %xmm0
    vmovsd  %xmm0, -216(%rbp)
    vmovsd  -416(%rbp), %xmm0
    vmovsd  %xmm0, -208(%rbp)
    jmp     .Lstore_flux

.Luse_FR:
    vmovsd  -288(%rbp), %xmm0
    vmovsd  %xmm0, -240(%rbp)
    vmovsd  -280(%rbp), %xmm0
    vmovsd  %xmm0, -232(%rbp)
    vmovsd  -272(%rbp), %xmm0
    vmovsd  %xmm0, -224(%rbp)
    vmovsd  -264(%rbp), %xmm0
    vmovsd  %xmm0, -216(%rbp)
    vmovsd  -256(%rbp), %xmm0
    vmovsd  %xmm0, -208(%rbp)
    jmp     .Lstore_flux

.Lno_hybrid:
    vmovsd  -320(%rbp), %xmm0
    vcomisd .Lzero(%rip), %xmm0
    jge     .Luse_FL
    vmovsd  -336(%rbp), %xmm0
    vcomisd .Lzero(%rip), %xmm0
    jle     .Luse_FR

    ; HLLC
    vmovsd  (%r14), %xmm0
    vmovsd  -320(%rbp), %xmm1
    vmovsd  8(%r14), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -200(%rbp)

    vmovsd  (%r15), %xmm0
    vmovsd  -336(%rbp), %xmm1
    vmovsd  8(%r15), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -192(%rbp)

    vmovsd  -192(%rbp), %xmm0
    vmulsd  8(%r15), %xmm0, %xmm0
    vmovsd  -200(%rbp), %xmm1
    vmulsd  8(%r14), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%r14), %xmm0, %xmm0
    vsubsd  32(%r15), %xmm0, %xmm0
    vmovsd  -192(%rbp), %xmm1
    vmovsd  -200(%rbp), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -184(%rbp)

    vmovsd  -200(%rbp), %xmm0
    vmovsd  -184(%rbp), %xmm1
    vsubsd  8(%r14), %xmm1, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%r14), %xmm0, %xmm0
    vmovsd  %xmm0, -176(%rbp)

    vmovsd  -184(%rbp), %xmm0
    vcomisd .Lzero(%rip), %xmm0
    jl      .Luse_R
    movq    %r14, %rax
    vmovsd  -320(%rbp), %xmm0
    jmp     .Lgot_K
.Luse_R:
    movq    %r15, %rax
    vmovsd  -336(%rbp), %xmm0
.Lgot_K:
    vmovsd  (%rax), %xmm6
    vmovsd  8(%rax), %xmm7
    vmovsd  16(%rax), %xmm8
    vmovsd  24(%rax), %xmm9
    vmovsd  32(%rax), %xmm10
    vmovsd  48(%rax), %xmm11

    vmovsd  %xmm0, %xmm12
    vsubsd  %xmm7, %xmm12, %xmm12
    vmovsd  %xmm0, %xmm13
    vsubsd  -184(%rbp), %xmm13, %xmm13

    vmovsd  %xmm6, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vdivsd  %xmm13, %xmm5, %xmm5
    vmovsd  %xmm5, -160(%rbp)

    vmulsd  -184(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -152(%rbp)

    vmovsd  %xmm6, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vdivsd  %xmm13, %xmm5, %xmm5
    vmovsd  %xmm5, -144(%rbp)

    vmovsd  %xmm6, %xmm5
    vmulsd  %xmm9, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vdivsd  %xmm13, %xmm5, %xmm5
    vmovsd  %xmm5, -136(%rbp)

    vmovsd  %xmm6, %xmm5
    vmulsd  %xmm7, %xmm7, %xmm1
    vmulsd  %xmm8, %xmm8, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm9, %xmm9, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  .L0p5(%rip), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm11, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vmovsd  -176(%rbp), %xmm1
    vmulsd  -184(%rbp), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm10, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm5, %xmm5
    vdivsd  %xmm13, %xmm5, %xmm5
    vmovsd  %xmm5, -128(%rbp)

    cmpq    %r14, %rax
    jne     .Lchoose_R2
    vmovsd  -448(%rbp), %xmm0
    vmovsd  %xmm0, -432(%rbp)
    vmovsd  -440(%rbp), %xmm0
    vmovsd  %xmm0, -424(%rbp)
    vmovsd  -432(%rbp), %xmm0
    vmovsd  %xmm0, -416(%rbp)
    vmovsd  -424(%rbp), %xmm0
    vmovsd  %xmm0, -408(%rbp)
    vmovsd  -416(%rbp), %xmm0
    vmovsd  %xmm0, -400(%rbp)
    jmp     .Lhave_FK
.Lchoose_R2:
    vmovsd  -288(%rbp), %xmm0
    vmovsd  %xmm0, -432(%rbp)
    vmovsd  -280(%rbp), %xmm0
    vmovsd  %xmm0, -424(%rbp)
    vmovsd  -272(%rbp), %xmm0
    vmovsd  %xmm0, -416(%rbp)
    vmovsd  -264(%rbp), %xmm0
    vmovsd  %xmm0, -408(%rbp)
    vmovsd  -256(%rbp), %xmm0
    vmovsd  %xmm0, -400(%rbp)
.Lhave_FK:

    vmovsd  -432(%rbp), %xmm1
    vmovsd  -160(%rbp), %xmm2
    vsubsd  -416(%rbp), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, -240(%rbp)

    vmovsd  -424(%rbp), %xmm1
    vmovsd  -152(%rbp), %xmm2
    vsubsd  -408(%rbp), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, -232(%rbp)

    vmovsd  -416(%rbp), %xmm1
    vmovsd  -144(%rbp), %xmm2
    vsubsd  -400(%rbp), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, -224(%rbp)

    vmovsd  -408(%rbp), %xmm1
    vmovsd  -136(%rbp), %xmm2
    vsubsd  -392(%rbp), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, -216(%rbp)

    vmovsd  -400(%rbp), %xmm1
    vmovsd  -128(%rbp), %xmm2
    vsubsd  -384(%rbp), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, -208(%rbp)

.Lstore_flux:
    ; Artificial viscosity
    vmovsd  -72(%rbp), %xmm0
    vcomisd .Lzero(%rip), %xmm0
    je      .Lskip_visc

    ; nu = cvisc * max(u_A - u_B, 0)
    movq    %r13, %rax
    addq    $2, %rax
    imulq   $7, %rax
    addq    $1, %rax
    movq    -16(%rbp), %rdx
    vmovsd  (%rdx,%rax,8), %xmm1

    movq    %r13, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $1, %rax
    vmovsd  (%rdx,%rax,8), %xmm2

    vsubsd  %xmm2, %xmm1, %xmm1
    vmaxsd  .Lzero(%rip), %xmm1, %xmm1
    vmulsd  -72(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, -248(%rbp)

    ; C_A
    movq    %r13, %rax
    addq    $2, %rax
    imulq   $7, %rax
    movq    -16(%rbp), %rdx
    vmovsd  (%rdx,%rax,8), %xmm0
    vmovsd  %xmm0, -416(%rbp)
    vmovsd  8(%rdx,%rax,8), %xmm1
    vmovsd  16(%rdx,%rax,8), %xmm2
    vmovsd  24(%rdx,%rax,8), %xmm3
    vmovsd  48(%rdx,%rax,8), %xmm4
    vmovsd  %xmm0, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, -408(%rbp)
    vmovsd  %xmm0, %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  %xmm5, -400(%rbp)
    vmovsd  %xmm0, %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vmovsd  %xmm5, -392(%rbp)
    vmulsd  %xmm1, %xmm1, %xmm5
    vmulsd  %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .L0p5(%rip), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, -384(%rbp)

    ; C_B
    movq    %r13, %rax
    addq    $3, %rax
    imulq   $7, %rax
    vmovsd  (%rdx,%rax,8), %xmm0
    vmovsd  %xmm0, -352(%rbp)
    vmovsd  8(%rdx,%rax,8), %xmm1
    vmovsd  16(%rdx,%rax,8), %xmm2
    vmovsd  24(%rdx,%rax,8), %xmm3
    vmovsd  48(%rdx,%rax,8), %xmm4
    vmovsd  %xmm0, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, -344(%rbp)
    vmovsd  %xmm0, %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  %xmm5, -336(%rbp)
    vmovsd  %xmm0, %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vmovsd  %xmm5, -328(%rbp)
    vmulsd  %xmm1, %xmm1, %xmm5
    vmulsd  %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .L0p5(%rip), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, -320(%rbp)

    ; F += nu*(C_A - C_B)
    vmovsd  -248(%rbp), %xmm0
    vmovsd  -416(%rbp), %xmm1
    vsubsd  -352(%rbp), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  -240(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, -240(%rbp)

    vmovsd  -408(%rbp), %xmm1
    vsubsd  -344(%rbp), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  -232(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, -232(%rbp)

    vmovsd  -400(%rbp), %xmm1
    vsubsd  -336(%rbp), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  -224(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, -224(%rbp)

    vmovsd  -392(%rbp), %xmm1
    vsubsd  -328(%rbp), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  -216(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, -216(%rbp)

    vmovsd  -384(%rbp), %xmm1
    vsubsd  -320(%rbp), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  -208(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, -208(%rbp)

.Lskip_visc:
    ; Store final flux
    movq    -40(%rbp), %rax
    movq    %r13, %rcx
    imulq   $40, %rcx, %rcx
    addq    %rcx, %rax
    vmovsd  -240(%rbp), %xmm0
    vmovsd  %xmm0, (%rax)
    vmovsd  -232(%rbp), %xmm0
    vmovsd  %xmm0, 8(%rax)
    vmovsd  -224(%rbp), %xmm0
    vmovsd  %xmm0, 16(%rax)
    vmovsd  -216(%rbp), %xmm0
    vmovsd  %xmm0, 24(%rax)
    vmovsd  -208(%rbp), %xmm0
    vmovsd  %xmm0, 32(%rax)

.Lflux_done_face:
    incq    %r13
    jmp     flux_loop
flux_done:

    addq    $512, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Labs_mask:    .quad 0x7fffffffffffffff
.L1e99:        .double 1e-99
.L0p85:        .double 0.85
.L0p1:         .double 0.1
.L1p0:         .double 1.0
.L0p75:        .double 0.75
.L0p5:         .double 0.5
.L1e36:        .double 1e-36
.L0p25:        .double 0.25
.L13div12:     .double 1.0833333333333333
.L2p0:         .double 2.0
.L3p0:         .double 3.0
.L4p0:         .double 4.0
.L5p0:         .double 5.0
.L6p0:         .double 6.0
.L7p0:         .double 7.0
.L11p0:        .double 11.0
.L0p3:         .double 0.3
.L0p6:         .double 0.6
.Lzero:        .double 0.0
