    .text
    .globl ni_faceflux

# Function: ni_faceflux
# Arguments (System V):
#   rdi = n
#   rsi = q
#   rdx = shock
#   rcx = hybrid
#   xmm0 = tiny
#   xmm1 = smalldens
#   xmm2 = smallpres
#   xmm3 = cvisc
#   r8  = flux

# Cell data layout (7 doubles per cell):
#   offset 0: rho
#   offset 1: u
#   offset 2: v
#   offset 3: w
#   offset 4: p
#   offset 5: gamma
#   offset 6: re

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $320, %rsp
    
    # Save arguments
    movq    %rdi, -8(%rbp)      # n
    movq    %rsi, -16(%rbp)     # q
    movq    %rdx, -24(%rbp)     # shock
    movq    %rcx, -32(%rbp)     # hybrid
    movq    %r8, -40(%rbp)      # flux
    vmovsd  %xmm0, -48(%rbp)    # tiny
    vmovsd  %xmm1, -56(%rbp)    # smalldens
    vmovsd  %xmm2, -64(%rbp)    # smallpres
    vmovsd  %xmm3, -72(%rbp)    # cvisc
    
    # m = n+2 (number of cell states to process: -1 to n)
    movq    -8(%rbp), %rax
    addq    $2, %rax
    movq    %rax, -80(%rbp)
    
    # Allocate arrays on stack:
    # flat[m], left[m*7], right[m*7]
    # We'll use fixed offsets relative to rbp for simplicity
    # flat at -80 - m*8 (we'll use rsp-based allocation)
    movq    -80(%rbp), %rax
    leaq    (%rax,%rax,8), %rcx  # m*9
    leaq    (%rcx,%rcx,4), %rcx  # m*45 (not needed, we'll just use dynamic)
    
    # Use stack pointer for arrays - allocate enough space
    # flat: m*8
    # left: m*7*8 = m*56
    # right: m*7*8 = m*56
    movq    %rsp, %r9
    movq    -80(%rbp), %rax
    leaq    (%rax,%rax,8), %rcx       # m*9
    leaq    (%rcx,%rcx,4), %rcx       # m*45 (not quite right, but we'll manage)
    
    # Simpler: just use a large fixed stack allocation (we'll use the 320 bytes)
    # flat is at -80 (relative to rbp), using -80-320 region for arrays
    # flat: [rbp-328] for 64 elements, left: [rbp-328-56m], right: [rbp-328-112m]
    # For simplicity, we'll allocate on the stack dynamically
    
    # Save base pointers in local vars
    leaq    -96(%rbp), %rax
    movq    %rax, -88(%rbp)     # flat_base (we'll adjust later)
    
    # For simplicity, we'll use a simpler approach: 
    # flat is at %rsp
    # left is at %rsp + flat_size
    # right is at %rsp + flat_size + left_size
    
    movq    %rsp, %r9
    movq    %r9, -96(%rbp)      # flat_base
    
    # Compute sizes
    movq    -80(%rbp), %rax     # m
    shlq    $3, %rax            # m*8
    movq    %rax, -104(%rbp)    # flat_size
    
    movq    -80(%rbp), %rax     # m
    imulq   $56, %rax, %rax     # m*56
    movq    %rax, -112(%rbp)    # left_size = right_size
    
    # left_base = flat_base + flat_size
    movq    -96(%rbp), %rax
    addq    -104(%rbp), %rax
    movq    %rax, -120(%rbp)    # left_base
    
    # right_base = left_base + left_size
    movq    -120(%rbp), %rax
    addq    -112(%rbp), %rax
    movq    %rax, -128(%rbp)    # right_base
    
    # ============ STEP 1: Flattening coefficients ============
    # for c_off = 0 .. m-1 (c = -1 to n)
    xorq    %r10, %r10
flatten_loop:
    movq    -80(%rbp), %rax
    cmpq    %rax, %r10
    jge     flatten_done
    
    # c = r10 - 1
    leaq    -1(%r10), %r11
    
    # d1 = |p[c+1] - p[c-1]|
    # p index = (c+1+3)*7 + 4 = (c+4)*7 + 4
    leaq    4(%r11), %rax       # c+4
    imulq   $7, %rax
    addq    $4, %rax            # +4 for p
    movq    -16(%rbp), %rdx
    vmovsd  (%rdx,%rax,8), %xmm0
    
    leaq    2(%r11), %rax       # c-1+3 = c+2
    imulq   $7, %rax
    addq    $4, %rax
    vmovsd  (%rdx,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vandpd  .Labs_mask(%rip), %xmm0, %xmm0  # d1 abs
    
    # d2 = |p[c+2] - p[c-2]|
    leaq    5(%r11), %rax       # c+2+3 = c+5
    imulq   $7, %rax
    addq    $4, %rax
    vmovsd  (%rdx,%rax,8), %xmm1
    
    leaq    1(%r11), %rax       # c-2+3 = c+1
    imulq   $7, %rax
    addq    $4, %rax
    vmovsd  (%rdx,%rax,8), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vandpd  .Labs_mask(%rip), %xmm1, %xmm1  # d2 abs
    
    # b = d1 / max(d2, 1e-99)
    vmovsd  .L1e99(%rip), %xmm2
    vmaxsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm3  # b
    
    # z = d1 / (gamma[c] * p[c])
    # gamma index: (c+3)*7 + 5
    leaq    3(%r11), %rax
    imulq   $7, %rax
    addq    $5, %rax
    vmovsd  (%rdx,%rax,8), %xmm1  # gamma[c]
    addq    $-1, %rax             # p index = gamma+(-1) = +4
    vmovsd  (%rdx,%rax,8), %xmm2  # p[c]
    vmulsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm4  # z
    
    # a = max(0, min(1, (0.85 - b)/0.10))
    vmovsd  .L0p85(%rip), %xmm1
    vsubsd  %xmm3, %xmm1, %xmm1
    vdivsd  .L0p1(%rip), %xmm1, %xmm1
    vmovsd  .L1p0(%rip), %xmm2
    vminsd  %xmm2, %xmm1, %xmm1
    vxorps  %xmm5, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm1, %xmm1  # a
    
    # g = 1
    vmovsd  .L1p0(%rip), %xmm6
    
    # if u[c+1] < u[c]:
    # u index: (c+1+3)*7 + 1 = (c+4)*7+1
    leaq    4(%r11), %rax
    imulq   $7, %rax
    addq    $1, %rax
    vmovsd  (%rdx,%rax,8), %xmm2  # u[c+1]
    leaq    3(%r11), %rax
    imulq   $7, %rax
    addq    $1, %rax
    vmovsd  (%rdx,%rax,8), %xmm3  # u[c]
    vcomisd %xmm3, %xmm2
    jae     .Lskip_g_update
    
    # g = max(a, min(1, (0.75 - z)/0.5))
    vmovsd  .L0p75(%rip), %xmm2
    vsubsd  %xmm4, %xmm2, %xmm2
    vdivsd  .L0p5(%rip), %xmm2, %xmm2
    vmovsd  .L1p0(%rip), %xmm3
    vminsd  %xmm3, %xmm2, %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm6
.Lskip_g_update:
    
    # flat[c] = min(1, g)
    vmovsd  .L1p0(%rip), %xmm2
    vminsd  %xmm2, %xmm6, %xmm6
    
    # store flat[r10]
    movq    -96(%rbp), %rax
    vmovsd  %xmm6, (%rax,%r10,8)
    
    incq    %r10
    jmp     flatten_loop
flatten_done:
    
    # ============ STEP 2: Face states ============
    # for c_off = 0 .. m-1
    xorq    %r10, %r10
face_loop:
    movq    -80(%rbp), %rax
    cmpq    %rax, %r10
    jge     face_done
    
    leaq    -1(%r10), %r11  # c
    
    # for each variable k = 0..6
    xorq    %r12, %r12
var_loop:
    cmpq    $7, %r12
    jge     var_done
    
    # Load s0..s4
    # s0 = var k of cell c-2 => index (c-2+3)*7+k = (c+1)*7+k
    leaq    1(%r11), %rax
    imulq   $7, %rax
    addq    %r12, %rax
    movq    -16(%rbp), %rdx
    vmovsd  (%rdx,%rax,8), %xmm0
    
    # s1 = cell c-1 => (c+2)*7+k
    leaq    2(%r11), %rax
    imulq   $7, %rax
    addq    %r12, %rax
    vmovsd  (%rdx,%rax,8), %xmm1
    
    # s2 = cell c => (c+3)*7+k
    leaq    3(%r11), %rax
    imulq   $7, %rax
    addq    %r12, %rax
    vmovsd  (%rdx,%rax,8), %xmm2
    
    # s3 = cell c+1 => (c+4)*7+k
    leaq    4(%r11), %rax
    imulq   $7, %rax
    addq    %r12, %rax
    vmovsd  (%rdx,%rax,8), %xmm3
    
    # s4 = cell c+2 => (c+5)*7+k
    leaq    5(%r11), %rax
    imulq   $7, %rax
    addq    %r12, %rax
    vmovsd  (%rdx,%rax,8), %xmm4
    
    # Compute R1 = (2*s0 - 7*s1 + 11*s2)/6
    vmovsd  .L2p0(%rip), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  .L7p0(%rip), %xmm6
    vfnmaddsd %xmm6, %xmm1, %xmm5, %xmm5
    vmovsd  .L11p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm2, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -136(%rbp)  # R1
    
    # R2 = (-s1 + 5*s2 + 2*s3)/6
    vxorps  %xmm5, %xmm5, %xmm5
    vsubsd  %xmm1, %xmm5, %xmm5
    vmovsd  .L5p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm2, %xmm5, %xmm5
    vmovsd  .L2p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm3, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -144(%rbp)  # R2
    
    # R3 = (2*s2 + 5*s3 - s4)/6
    vmovsd  .L2p0(%rip), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  .L5p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm3, %xmm5, %xmm5
    vsubsd  %xmm4, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -152(%rbp)  # R3
    
    # L1 = (-s0 + 5*s1 + 2*s2)/6
    vxorps  %xmm5, %xmm5, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vmovsd  .L5p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm1, %xmm5, %xmm5
    vmovsd  .L2p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm2, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -160(%rbp)  # L1
    
    # L2 = (2*s1 + 5*s2 - s3)/6
    vmovsd  .L2p0(%rip), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  .L5p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm2, %xmm5, %xmm5
    vsubsd  %xmm3, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -168(%rbp)  # L2
    
    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    vmovsd  .L11p0(%rip), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  .L7p0(%rip), %xmm6
    vfnmaddsd %xmm6, %xmm3, %xmm5, %xmm5
    vmovsd  .L2p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm4, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -176(%rbp)  # L3
    
    # Compute smoothness b1, b2, b3
    # b1 = 13/12*(s0-2s1+s2)^2 + 0.25*(s0-4s1+3s2)^2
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
    vmovsd  %xmm5, -184(%rbp)  # b1
    
    # b2 = 13/12*(s1-2s2+s3)^2 + 0.25*(s1-s3)^2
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
    vmovsd  %xmm5, -192(%rbp)  # b2
    
    # b3 = 13/12*(s2-2s3+s4)^2 + 0.25*(3s2-4s3+s4)^2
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
    vmovsd  %xmm5, -200(%rbp)  # b3
    
    # tau = |b1 - b3|
    vmovsd  -184(%rbp), %xmm5
    vmovsd  -200(%rbp), %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vandpd  .Labs_mask(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -208(%rbp)
    
    # c1 = 1 + tau/(b1 + 1e-36)
    vmovsd  -184(%rbp), %xmm5
    vaddsd  .L1e36(%rip), %xmm5, %xmm5
    vmovsd  -208(%rbp), %xmm6
    vdivsd  %xmm5, %xmm6, %xmm6
    vmovsd  .L1p0(%rip), %xmm5
    vaddsd  %xmm6, %xmm5, %xmm6
    vmovsd  %xmm6, -216(%rbp)
    
    # c2 = 1 + tau/(b2 + 1e-36)
    vmovsd  -192(%rbp), %xmm5
    vaddsd  .L1e36(%rip), %xmm5, %xmm5
    vmovsd  -208(%rbp), %xmm6
    vdivsd  %xmm5, %xmm6, %xmm6
    vmovsd  .L1p0(%rip), %xmm5
    vaddsd  %xmm6, %xmm5, %xmm6
    vmovsd  %xmm6, -224(%rbp)
    
    # c3 = 1 + tau/(b3 + 1e-36)
    vmovsd  -200(%rbp), %xmm5
    vaddsd  .L1e36(%rip), %xmm5, %xmm5
    vmovsd  -208(%rbp), %xmm6
    vdivsd  %xmm5, %xmm6, %xmm6
    vmovsd  .L1p0(%rip), %xmm5
    vaddsd  %xmm6, %xmm5, %xmm6
    vmovsd  %xmm6, -232(%rbp)
    
    # Right weights: (0.1,0.6,0.3)*c / sum
    vmovsd  .L0p1(%rip), %xmm5
    vmulsd  -216(%rbp), %xmm5, %xmm5
    vmovsd  .L0p6(%rip), %xmm6
    vmulsd  -224(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .L0p3(%rip), %xmm6
    vmulsd  -232(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, -240(%rbp)  # sum
    
    vmovsd  .L0p1(%rip), %xmm5
    vmulsd  -216(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -248(%rbp)  # w1r
    
    vmovsd  .L0p6(%rip), %xmm5
    vmulsd  -224(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -256(%rbp)  # w2r
    
    vmovsd  .L0p3(%rip), %xmm5
    vmulsd  -232(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -264(%rbp)  # w3r
    
    # r = w1*R1 + w2*R2 + w3*R3
    vmovsd  -248(%rbp), %xmm5
    vmulsd  -136(%rbp), %xmm5, %xmm5
    vmovsd  -256(%rbp), %xmm6
    vmulsd  -144(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  -264(%rbp), %xmm6
    vmulsd  -152(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, -272(%rbp)  # r
    
    # Left weights: (0.3,0.6,0.1)*c / sum
    vmovsd  .L0p3(%rip), %xmm5
    vmulsd  -216(%rbp), %xmm5, %xmm5
    vmovsd  .L0p6(%rip), %xmm6
    vmulsd  -224(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .L0p1(%rip), %xmm6
    vmulsd  -232(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, -240(%rbp)  # sum
    
    vmovsd  .L0p3(%rip), %xmm5
    vmulsd  -216(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -248(%rbp)  # w1l
    
    vmovsd  .L0p6(%rip), %xmm5
    vmulsd  -224(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -256(%rbp)  # w2l
    
    vmovsd  .L0p1(%rip), %xmm5
    vmulsd  -232(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -264(%rbp)  # w3l
    
    # l = w1*L1 + w2*L2 + w3*L3
    vmovsd  -248(%rbp), %xmm5
    vmulsd  -160(%rbp), %xmm5, %xmm5
    vmovsd  -256(%rbp), %xmm6
    vmulsd  -168(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  -264(%rbp), %xmm6
    vmulsd  -176(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, -280(%rbp)  # l
    
    # Flatten mixing
    movq    -96(%rbp), %rax
    vmovsd  (%rax,%r10,8), %xmm0  # flat[c]
    vmovsd  .L1p0(%rip), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1   # 1-flat
    
    # l = flat*l + (1-flat)*s2
    vmovsd  -280(%rbp), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, -288(%rbp)
    vmovsd  -280(%rbp), %xmm2  # actually this is original l, but we need s2
    # use s2 from earlier (xmm2 was overwritten, so reload)
    # s2 is still needed - reload from q
    leaq    3(%r11), %rax
    imulq   $7, %rax
    addq    %r12, %rax
    movq    -16(%rbp), %rdx
    vmovsd  (%rdx,%rax,8), %xmm3  # s2
    vmovsd  -280(%rbp), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, -280(%rbp)
    
    # r = flat*r + (1-flat)*s2
    vmovsd  -272(%rbp), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, -272(%rbp)
    
    # Monotonicity check: if (r-s2)*(s2-l) <= 0 -> l=s2, r=s2
    vmovsd  -272(%rbp), %xmm0
    vsubsd  %xmm3, %xmm0, %xmm0  # r-s2
    vmovsd  %xmm3, %xmm1
    vsubsd  -280(%rbp), %xmm1, %xmm1  # s2-l
    vmulsd  %xmm1, %xmm0, %xmm0
    vxorps  %xmm1, %xmm1, %xmm1
    vcomisd %xmm0, %xmm1
    jg      .Lno_reset
    vmovsd  %xmm3, -272(%rbp)
    vmovsd  %xmm3, -280(%rbp)
.Lno_reset:
    
    # Store left[c][k] and right[c][k]
    # left_base + c_off*56 + k*8
    movq    -120(%rbp), %rax
    movq    %r10, %rcx
    imulq   $56, %rcx
    addq    %rcx, %rax
    addq    %r12, %rax
    leaq    (%rax,%rax,8), %rax  # multiply by 8: actually need to scale by 8
    # Better: use proper indexing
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
    
    # Apply clamps: rho=max(rho,smalldens), p=max(p,smallpres)
    # left[c]
    movq    -120(%rbp), %rax
    movq    %r10, %rcx
    imulq   $56, %rcx, %rcx
    addq    %rcx, %rax
    vmovsd  -56(%rbp), %xmm0  # smalldens
    vmovsd  (%rax), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    vmovsd  -64(%rbp), %xmm0  # smallpres
    vmovsd  32(%rax), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 32(%rax)
    
    # right[c]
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
    
    # ============ STEP 3: Riemann flux ============
    # for f = 0 .. n
    xorq    %r13, %r13
flux_loop:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r13
    jge     flux_done
    
    # L = right[f-1] (offset f in right array, since c_off = f-1+1 = f)
    # R = left[f] (offset f+1 in left array)
    movq    -128(%rbp), %rax
    movq    %r13, %rcx
    imulq   $56, %rcx, %rcx
    addq    %rcx, %rax
    movq    %rax, %r14  # Lptr
    
    movq    -120(%rbp), %rax
    movq    %r13, %rcx
    incq    %rcx
    imulq   $56, %rcx, %rcx
    addq    %rcx, %rax
    movq    %rax, %r15  # Rptr
    
    # Load L and R primitives
    vmovsd  (%r14), %xmm0   # rho_L
    vmovsd  8(%r14), %xmm1  # u_L
    vmovsd  16(%r14), %xmm2 # v_L
    vmovsd  24(%r14), %xmm3 # w_L
    vmovsd  32(%r14), %xmm4 # p_L
    vmovsd  40(%r14), %xmm5 # gamma_L
    vmovsd  48(%r14), %xmm6 # re_L
    
    vmovsd  (%r15), %xmm7   # rho_R
    vmovsd  8(%r15), %xmm8  # u_R
    vmovsd  16(%r15), %xmm9 # v_R
    vmovsd  24(%r15), %xmm10# w_R
    vmovsd  32(%r15), %xmm11# p_R
    vmovsd  40(%r15), %xmm12# gamma_R
    vmovsd  48(%r15), %xmm13# re_R
    
    # Check min(rho_L, rho_R, p_L, p_R) < tiny
    vmovsd  -48(%rbp), %xmm14  # tiny
    vminpd  %xmm0, %xmm7, %xmm15
    vminpd  %xmm4, %xmm11, %xmm16
    vminpd  %xmm16, %xmm15, %xmm15
    vcomisd %xmm14, %xmm15
    jae     .Lnot_tiny
    
    # Tiny case: zero flux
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
    # Compute sound speeds
    # c_L = sqrt(gamma_L * p_L / rho_L)
    vmovsd  %xmm0, -288(%rbp)
    vmovsd  %xmm4, -296(%rbp)
    vmulsd  %xmm4, %xmm5, %xmm0
    vdivsd  -288(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, -304(%rbp)  # c_L
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    vmovsd  %xmm7, -288(%rbp)
    vmovsd  %xmm11, -296(%rbp)
    vmulsd  %xmm11, %xmm12, %xmm0
    vdivsd  -288(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, -312(%rbp)  # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    vmovsd  %xmm1, %xmm0
    vsubsd  -304(%rbp), %xmm0, %xmm0
    vmovsd  %xmm8, %xmm1
    vsubsd  -312(%rbp), %xmm1, %xmm1
    vminpd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -320(%rbp)  # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    vmovsd  %xmm1, %xmm0  # need reload original u_L (xmm1 was 1? No, xmm1 still has original u_L? No - we overwrote xmm1)
    # Reload from Lptr
    vmovsd  8(%r14), %xmm1
    vaddsd  -304(%rbp), %xmm1, %xmm0
    vmovsd  8(%r15), %xmm1
    vaddsd  -312(%rbp), %xmm1, %xmm1
    vmaxpd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -336(%rbp)  # SR
    
    # Compute U_L, F_L, U_R, F_R
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, 0.5*rho_L*(u_L^2+v_L^2+w_L^2)+re_L)
    vmovsd  (%r14), %xmm0  # rho_L
    vmovsd  8(%r14), %xmm1 # u_L
    vmovsd  16(%r14), %xmm2# v_L
    vmovsd  24(%r14), %xmm3# w_L
    vmovsd  48(%r14), %xmm6# re_L
    
    vmovsd  %xmm0, -416(%rbp)  # U_L[0]
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, -408(%rbp)  # U_L[1]
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, -400(%rbp)  # U_L[2]
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, -392(%rbp)  # U_L[3]
    
    # energy
    vmulsd  %xmm1, %xmm1, %xmm4
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  .L0p5(%rip), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, -384(%rbp)  # U_L[4]
    
    # F_L = U_L * u_L (component-wise)
    vmovsd  -416(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -448(%rbp)  # F_L[0]
    vmovsd  -408(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%r14), %xmm0, %xmm0  # + p_L
    vmovsd  %xmm0, -440(%rbp)  # F_L[1]
    vmovsd  -400(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -432(%rbp)  # F_L[2]
    vmovsd  -392(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -424(%rbp)  # F_L[3]
    vmovsd  -384(%rbp), %xmm0
    vaddsd  32(%r14), %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -416(%rbp)  # F_L[4] (use -416 for temp)
    
    # Similarly for R
    vmovsd  (%r15), %xmm0  # rho_R
    vmovsd  8(%r15), %xmm1 # u_R
    vmovsd  16(%r15), %xmm2# v_R
    vmovsd  24(%r15), %xmm3# w_R
    vmovsd  48(%r15), %xmm6# re_R
    
    vmovsd  %xmm0, -352(%rbp)  # U_R[0]
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, -344(%rbp)  # U_R[1]
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, -336(%rbp)  # U_R[2] (temporarily use -336)
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, -328(%rbp)  # U_R[3]
    
    vmulsd  %xmm1, %xmm1, %xmm4
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  .L0p5(%rip), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, -320(%rbp)  # U_R[4]
    
    # F_R
    vmovsd  -352(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -288(%rbp)  # F_R[0]
    vmovsd  -344(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%r15), %xmm0, %xmm0
    vmovsd  %xmm0, -280(%rbp)  # F_R[1]
    vmovsd  -336(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -272(%rbp)  # F_R[2]
    vmovsd  -328(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -264(%rbp)  # F_R[3]
    vmovsd  -320(%rbp), %xmm0
    vaddsd  32(%r15), %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -256(%rbp)  # F_R[4]
    
    # Check hybrid + shock
    movq    -32(%rbp), %rax  # hybrid
    testq   %rax, %rax
    je      .Lno_hybrid
    
    # shock[f] (cell f-1 => shock index f-1+1 = f) and shock[f+1] (cell f => f+1)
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
    # Hybrid flux
    vmovsd  -320(%rbp), %xmm0  # SL
    vcomisd .Lzero(%rip), %xmm0
    jg      .Luse_FL
    vmovsd  -336(%rbp), %xmm0  # SR
    vcomisd .Lzero(%rip), %xmm0
    jl      .Luse_FR
    
    # Weighted: F = (SR*F_L - SL*F_R + SR*SL*(U_R-U_L))/(SR-SL)
    vmovsd  -336(%rbp), %xmm0
    vsubsd  -320(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -248(%rbp)  # SR-SL
    
    # Component 0
    vmovsd  -336(%rbp), %xmm0
    vmulsd  -448(%rbp), %xmm0, %xmm0
    vmovsd  -320(%rbp), %xmm1
    vmulsd  -288(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -336(%rbp), %xmm1
    vmulsd  -320(%rbp), %xmm1, %xmm1
    vmovsd  -352(%rbp), %xmm2
    vsubsd  -416(%rbp), %xmm2, %xmm2  # U_R[0] - U_L[0] (but -416 now F_L[4]! careful)
    # U_L[0] was stored at -416, but we overwrote -416 with F_L[4]
    # We need to save U_L values separately
    # Let's reload U_L[0] from original right array? No, from left array we still have
    # Lptr is in r14, so U_L[0] = rho_L = (%r14)
    vmovsd  (%r14), %xmm2
    vsubsd  %xmm2, %xmm2, %xmm2  # Actually compute U_R[0] - U_L[0]
    vmovsd  -352(%rbp), %xmm2
    vsubsd  (%r14), %xmm2, %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  -248(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -240(%rbp)
    
    # Component 1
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
    
    # Component 2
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
    
    # Component 3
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
    
    # Component 4
    vmovsd  -336(%rbp), %xmm0
    vmulsd  -416(%rbp), %xmm0, %xmm0  # F_L[4] (now at -416)
    vmovsd  -320(%rbp), %xmm1
    vmulsd  -256(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -336(%rbp), %xmm1
    vmulsd  -320(%rbp), %xmm1, %xmm1
    # U_R[4] - U_L[4] need reload from original arrays
    # U_L[4] = 0.5*rho_L*(u_L^2+...)+re_L
    vmovsd  (%r14), %xmm2  # rho_L
    vmovsd  8(%r14), %xmm3 # u_L
    vmovsd  16(%r14), %xmm4
    vmovsd  24(%r14), %xmm5
    vmulsd  %xmm3, %xmm3, %xmm6
    vmulsd  %xmm4, %xmm4, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm5, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  .L0p5(%rip), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  48(%r14), %xmm6, %xmm6  # U_L[4]
    vmovsd  -320(%rbp), %xmm2
    vsubsd  %xmm6, %xmm2, %xmm2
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
    # Standard HLLC
    vmovsd  -320(%rbp), %xmm0  # SL
    vcomisd .Lzero(%rip), %xmm0
    jge     .Luse_FL
    vmovsd  -336(%rbp), %xmm0  # SR
    vcomisd .Lzero(%rip), %xmm0
    jle     .Luse_FR
    
    # HLLC middle flux
    # lm = rho_L * (SL - u_L)
    vmovsd  (%r14), %xmm0
    vmovsd  -320(%rbp), %xmm1
    vmovsd  8(%r14), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -200(%rbp)  # lm
    
    # rm = rho_R * (SR - u_R)
    vmovsd  (%r15), %xmm0
    vmovsd  -336(%rbp), %xmm1
    vmovsd  8(%r15), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -192(%rbp)  # rm
    
    # qs = (rm*u_R - lm*u_L + p_L - p_R) / (rm - lm)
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
    vmovsd  %xmm0, -184(%rbp)  # qs
    
    # ps = lm*(qs - u_L) + p_L
    vmovsd  -200(%rbp), %xmm0
    vmovsd  -184(%rbp), %xmm1
    vsubsd  8(%r14), %xmm1, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%r14), %xmm0, %xmm0
    vmovsd  %xmm0, -176(%rbp)  # ps
    
    # Choose K = L if qs >= 0, else K = R
    vmovsd  -184(%rbp), %xmm0
    vcomisd .Lzero(%rip), %xmm0
    jl      .Luse_R
    # K = L, S = SL
    movq    %r14, %rax
    vmovsd  -320(%rbp), %xmm0
    jmp     .Lgot_K
.Luse_R:
    movq    %r15, %rax
    vmovsd  -336(%rbp), %xmm0
.Lgot_K:
    # Load K primitives from rax
    vmovsd  (%rax), %xmm6      # rho_K
    vmovsd  8(%rax), %xmm7     # u_K
    vmovsd  16(%rax), %xmm8    # v_K
    vmovsd  24(%rax), %xmm9    # w_K
    vmovsd  32(%rax), %xmm10   # p_K
    vmovsd  48(%rax), %xmm11   # re_K
    
    # nk = S - u_K
    vmovsd  %xmm0, %xmm12
    vsubsd  %xmm7, %xmm12, %xmm12  # nk
    
    # dk = S - qs
    vmovsd  %xmm0, %xmm13
    vsubsd  -184(%rbp), %xmm13, %xmm13  # dk
    
    # Us[0] = rho_K * nk / dk
    vmovsd  %xmm6, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vdivsd  %xmm13, %xmm5, %xmm5
    vmovsd  %xmm5, -160(%rbp)
    
    # Us[1] = Us[0] * qs
    vmulsd  -184(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -152(%rbp)
    
    # Us[2] = rho_K * v_K * nk / dk
    vmovsd  %xmm6, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vdivsd  %xmm13, %xmm5, %xmm5
    vmovsd  %xmm5, -144(%rbp)
    
    # Us[3] = rho_K * w_K * nk / dk
    vmovsd  %xmm6, %xmm5
    vmulsd  %xmm9, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vdivsd  %xmm13, %xmm5, %xmm5
    vmovsd  %xmm5, -136(%rbp)
    
    # Us[4] = ( (0.5*rho_K*(u_K^2+v_K^2+w_K^2) + re_K) * nk + ps*qs - p_K*u_K ) / dk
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
    
    # F = F_K + S*(Us - U_K)
    # Determine which side K is
    cmpq    %r14, %rax
    jne     .Lchoose_R2
    # K = L
    # U_K: -416..-384 (L)
    # F_K: -448..-416 (L)
    vmovsd  -448(%rbp), %xmm0
    vmovsd  %xmm0, -432(%rbp)  # F_K[0]
    vmovsd  -440(%rbp), %xmm0
    vmovsd  %xmm0, -424(%rbp)  # F_K[1]
    vmovsd  -432(%rbp), %xmm0
    vmovsd  %xmm0, -416(%rbp)  # F_K[2]
    vmovsd  -424(%rbp), %xmm0
    vmovsd  %xmm0, -408(%rbp)  # F_K[3]
    vmovsd  -416(%rbp), %xmm0
    vmovsd  %xmm0, -400(%rbp)  # F_K[4]
    jmp     .Lhave_FK
.Lchoose_R2:
    # K = R
    vmovsd  -288(%rbp), %xmm0
    vmovsd  %xmm0, -432(%rbp)  # F_R[0]
    vmovsd  -280(%rbp), %xmm0
    vmovsd  %xmm0, -424(%rbp)  # F_R[1]
    vmovsd  -272(%rbp), %xmm0
    vmovsd  %xmm0, -416(%rbp)  # F_R[2]
    vmovsd  -264(%rbp), %xmm0
    vmovsd  %xmm0, -408(%rbp)  # F_R[3]
    vmovsd  -256(%rbp), %xmm0
    vmovsd  %xmm0, -400(%rbp)  # F_R[4]
.Lhave_FK:
    
    # S still in xmm0 (either SL or SR)
    # Compute components of F = F_K + S*(Us - U_K)
    # F[0]
    vmovsd  -432(%rbp), %xmm1
    vmovsd  -160(%rbp), %xmm2
    vsubsd  -416(%rbp), %xmm2, %xmm2  # Us[0] - U_K[0]
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, -240(%rbp)
    
    # F[1]
    vmovsd  -424(%rbp), %xmm1
    vmovsd  -152(%rbp), %xmm2
    vsubsd  -408(%rbp), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, -232(%rbp)
    
    # F[2]
    vmovsd  -416(%rbp), %xmm1
    vmovsd  -144(%rbp), %xmm2
    vsubsd  -400(%rbp), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, -224(%rbp)
    
    # F[3]
    vmovsd  -408(%rbp), %xmm1
    vmovsd  -136(%rbp), %xmm2
    vsubsd  -392(%rbp), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, -216(%rbp)
    
    # F[4]
    vmovsd  -400(%rbp), %xmm1
    vmovsd  -128(%rbp), %xmm2
    vsubsd  -384(%rbp), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, -208(%rbp)
    
.Lstore_flux:
    # Artificial viscosity
    vmovsd  -72(%rbp), %xmm0  # cvisc
    vcomisd .Lzero(%rip), %xmm0
    je      .Lskip_visc
    
    # nu = cvisc * max(u_A - u_B, 0)
    # A = cell f-1, B = cell f
    # cell indices: f-1+3 = f+2, f+3 = f+3
    movq    %r13, %rax
    addq    $2, %rax  # (f-1+3) = f+2
    imulq   $7, %rax
    addq    $1, %rax  # u
    movq    -16(%rbp), %rdx
    vmovsd  (%rdx,%rax,8), %xmm1  # u_A
    
    movq    %r13, %rax
    addq    $3, %rax  # f+3
    imulq   $7, %rax
    addq    $1, %rax
    vmovsd  (%rdx,%rax,8), %xmm2  # u_B
    
    vsubsd  %xmm2, %xmm1, %xmm1
    vmaxsd  .Lzero(%rip), %xmm1, %xmm1
    vmulsd  -72(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, -248(%rbp)  # nu
    
    # Compute C_A and C_B (conservative variables)
    # C_A
    movq    %r13, %rax
    addq    $2, %rax
    imulq   $7, %rax
    vmovsd  (%rdx,%rax,8), %xmm0  # rho_A
    vmovsd  %xmm0, -416(%rbp)
    vmovsd  1(%rdx,%rax,8), %xmm1 # u_A (offset 1 = 8 bytes, but scale 8, so it's 1*8)
    # Actually offset 1*8 = 8, so 1(%rax,8) works? No - use proper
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
    
    # C_B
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
    
    # F += nu * (C_A - C_B)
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
    # Store flux[5*f+v]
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
    
    # Epilogue
    addq    $320, %rsp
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
