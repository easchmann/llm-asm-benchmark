    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    // Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           // align stack to 16 bytes

    // Move arguments to callee-saved regs
    movq    %rdi, %r15         // n
    movq    %rsi, %r12         // s0
    movq    %rdx, %r13         // s
    movq    %rcx, %r14         // flux

    // Broadcast scalar args to YMM registers
    vbroadcastsd %xmm0, %ymm8      // dt
    vbroadcastsd %xmm1, %ymm9      // dx
    vbroadcastsd %xmm2, %ymm10     // c1
    vbroadcastsd %xmm3, %ymm11     // c2
    vbroadcastsd %xmm4, %ymm12     // c3
    vbroadcastsd %xmm5, %ymm13     // smalldens
    vbroadcastsd %xmm6, %ymm14     // smalle

    // -1.0 constant
    movq    $0xBFF0000000000000, %rax
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15   // -1.0

    // 0.5 constant
    movq    $0x3FE0000000000000, %rax
    vmovq   %rax, %xmm7
    vbroadcastsd %xmm7, %ymm7     // 0.5

    // Loop counter
    xorl    %ebx, %ebx            // i = 0

.Lloop:
    cmpq    %r15, %rbx
    jae     .Lend

    // Compute byte offsets
    imulq   $48, %rbx, %rax       // 6 doubles * 8 = 48 bytes per cell
    movq    %r12, %rcx
    addq    %rax, %rcx            // &s0[i]
    movq    %r13, %rdx
    addq    %rax, %rdx            // &s[i]

    // Load s0 cell: rho0, vx0, vy0, vz0, E0
    vmovupd (%rcx), %ymm0         // [rho0, vx0, vy0, vz0, junk, junk, junk, junk]
    vmovsd  32(%rcx), %xmm1       // E0

    // Build U0 vector
    vpermq $0x00, %ymm0, %ymm2    // rho0 repeated
    vpermq $0x55, %ymm0, %ymm3    // vx0
    vpermq $0xAA, %ymm0, %ymm4    // vy0
    vpermq $0xFF, %ymm0, %ymm5    // vz0

    vmulpd  %ymm2, %ymm3, %ymm3   // rho0*vx0
    vmulpd  %ymm2, %ymm4, %ymm4   // rho0*vy0
    vmulpd  %ymm2, %ymm5, %ymm5   // rho0*vz0
    vbroadcastsd %xmm1, %ymm6     // E0
    vmulpd  %ymm2, %ymm6, %ymm6   // rho0*E0

    // Store U0 components to stack
    subq    $64, %rsp
    vmovsd  %xmm2, (%rsp)         // rho0
    vmovsd  %xmm3, 8(%rsp)        // rho0*vx0
    vmovsd  %xmm4, 16(%rsp)       // rho0*vy0
    vmovsd  %xmm5, 24(%rsp)       // rho0*vz0
    vmovsd  %xmm6, 32(%rsp)       // rho0*E0
    vmovupd (%rsp), %ymm6         // U0 in low 5 lanes
    addq    $64, %rsp

    // Load s cell: rho, vx, vy, vz, E
    vmovupd (%rdx), %ymm0         // [rho, vx, vy, vz, junk, ...]
    vmovsd  32(%rdx), %xmm1       // E

    vpermq $0x00, %ymm0, %ymm2    // rho
    vpermq $0x55, %ymm0, %ymm3    // vx
    vpermq $0xAA, %ymm0, %ymm4    // vy
    vpermq $0xFF, %ymm0, %ymm5    // vz

    vmulpd  %ymm2, %ymm3, %ymm3   // rho*vx
    vmulpd  %ymm2, %ymm4, %ymm4   // rho*vy
    vmulpd  %ymm2, %ymm5, %ymm5   // rho*vz
    vbroadcastsd %xmm1, %ymm0     // E
    vmulpd  %ymm2, %ymm0, %ymm0   // rho*E

    subq    $64, %rsp
    vmovsd  %xmm2, (%rsp)         // rho
    vmovsd  %xmm3, 8(%rsp)        // rho*vx
    vmovsd  %xmm4, 16(%rsp)       // rho*vy
    vmovsd  %xmm5, 24(%rsp)       // rho*vz
    vmovsd  %xmm0, 32(%rsp)       // rho*E
    vmovupd (%rsp), %ymm7         // Us in low 5 lanes
    addq    $64, %rsp

    // Compute flux difference: flux[i+1] - flux[i]
    // face index: i and i+1, each 5 doubles = 40 bytes
    imulq   $40, %rbx, %rax       // i*40
    movq    %r14, %rcx
    addq    %rax, %rcx            // &flux[i]
    
    vmovupd (%rcx), %ymm0         // flux[i] low 5 lanes
    vmovupd 40(%rcx), %ymm1       // flux[i+1]

    vsubpd  %ymm0, %ymm1, %ymm0   // diff

    // scale by -(dt/dx)
    vdivpd  %ymm9, %ymm8, %ymm1   // dt/dx
    vmulpd  %ymm15, %ymm1, %ymm1  // -(dt/dx)
    vmulpd  %ymm1, %ymm0, %ymm0   // scaled diff

    // Compute W = c1*U0 + c2*Us + c3*scaled_diff
    vmulpd  %ymm10, %ymm6, %ymm2  // c1*U0
    vmulpd  %ymm11, %ymm7, %ymm3  // c2*Us
    vaddpd  %ymm3, %ymm2, %ymm2   // c1*U0 + c2*Us
    vmulpd  %ymm12, %ymm0, %ymm0  // c3*diff
    vaddpd  %ymm0, %ymm2, %ymm2   // W vector in low 5 lanes

    // Extract W[0], W[1], W[2], W[3], W[4]
    vpermq $0x00, %ymm2, %ymm3    // W[0] broadcast
    vpermq $0x55, %ymm2, %ymm4    // W[1]
    vpermq $0xAA, %ymm2, %ymm5    // W[2]
    vpermq $0xFF, %ymm2, %ymm6    // W[3]
    // W[4] is in lane 4 - extract using vextractf128 and then extract scalar
    vextractf128 $1, %ymm2, %xmm0
    vmovsd  %xmm0, %xmm0          // just a no-op to keep xmm0 lower 64 bits

    // rho' = max(W[0], smalldens)
    vmaxpd  %ymm13, %ymm3, %ymm3  // rho' broadcast
    vmovsd  %xmm3, (%rdx)         // store s[0] (use first element)

    // vx' = W[1]/rho', vy' = W[2]/rho', vz' = W[3]/rho'
    vdivpd  %ymm3, %ymm4, %ymm4   // vx'
    vdivpd  %ymm3, %ymm5, %ymm5   // vy'
    vdivpd  %ymm3, %ymm6, %ymm6   // vz'

    vmovsd  %xmm4, 8(%rdx)
    vmovsd  %xmm5, 16(%rdx)
    vmovsd  %xmm6, 24(%rdx)

    // E' = max(W[4]/rho', smalle)
    // W[4] is in xmm0 (lower 64 bits of the extracted high half)
    vdivsd  %xmm3, %xmm0, %xmm0   // W[4]/rho'
    vmaxsd  %xmm14, %xmm0, %xmm0  // E'
    vmovsd  %xmm0, 32(%rdx)       // store E'

    // e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
    vmulpd  %ymm4, %ymm4, %ymm1   // vx'^2
    vfmadd231pd %ymm5, %ymm5, %ymm1 // + vy'^2
    vfmadd231pd %ymm6, %ymm6, %ymm1 // + vz'^2
    vmulpd  %ymm7, %ymm1, %ymm1   // 0.5 * sum_sq
    vsubpd  %ymm1, %ymm0, %ymm0   // E' - 0.5*sum
    vmaxpd  %ymm14, %ymm0, %ymm0  // max(..., smalle)
    vmovsd  %xmm0, 40(%rdx)       // store e'

    // Next iteration
    incq    %rbx
    jmp     .Lloop

.Lend:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spark_rkupdate, .-spark_rkupdate
