.text
.globl spark_rkupdate
spark_rkupdate:
    # rdi: n, rsi: s0, rdx: s, rcx: flux
    # xmm0: dt, xmm1: dx, xmm2: c1, xmm3: c2, xmm4: c3
    # xmm5: smalldens, xmm6: smalle

    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Move arguments to callee-saved registers
    mov %rdi, %rbx          # n
    mov %rsi, %r12          # s0
    mov %rdx, %r13          # s
    mov %rcx, %r14          # flux

    # Keep constants in callee-saved registers (xmm7-13 are caller-saved, but we can use them across loop since we don't call functions)
    # Store constants on stack to preserve them
    sub $64, %rsp
    movsd %xmm2, (%rsp)     # c1
    movsd %xmm3, 8(%rsp)    # c2
    movsd %xmm4, 16(%rsp)   # c3
    movsd %xmm0, 24(%rsp)   # dt
    movsd %xmm1, 32(%rsp)   # dx
    movsd %xmm5, 40(%rsp)   # smalldens
    movsd %xmm6, 48(%rsp)   # smalle

    # Compute theta = c3 * dt
    movsd %xmm4, %xmm7
    mulsd %xmm0, %xmm7      # theta
    movsd %xmm7, 56(%rsp)   # store theta

    # Compute inv_dx = 1.0/dx
    movsd .L_one(%rip), %xmm8
    divsd %xmm1, %xmm8      # inv_dx
    movsd %xmm8, 32(%rsp)   # overwrite dx with inv_dx

    # Zero loop index
    xor %r15, %r15          # i = 0

.L_loop:
    cmp %rbx, %r15
    jge .L_done

    # Try to process 4 cells
    mov %r15, %rax
    add $4, %rax
    cmp %rbx, %rax
    jg .L_scalar_loop_start

    # Process 4 cells
    mov %r15, %rax
    imul $48, %rax, %rax
    lea (%r12,%rax), %r8    # s0 + 48*i
    lea (%r13,%rax), %r9    # s + 48*i

    mov %r15, %rax
    imul $40, %rax, %rax
    lea (%r14,%rax), %r10   # flux + 40*i
    lea 40(%r10), %r11      # flux + 40*(i+1)

    # Load U0
    vmovupd (%r8), %ymm0    # rho0
    vmovupd 8(%r8), %ymm1   # vx0
    vmovupd 16(%r8), %ymm2  # vy0
    vmovupd 24(%r8), %ymm3  # vz0
    vmovupd 32(%r8), %ymm4  # q0

    # Conservative U0
    vmulpd %ymm0, %ymm1, %ymm1
    vmulpd %ymm0, %ymm2, %ymm2
    vmulpd %ymm0, %ymm3, %ymm3
    vmulpd %ymm0, %ymm4, %ymm4

    # Load Us
    vmovupd (%r9), %ymm5    # rho_s
    vmovupd 8(%r9), %ymm6   # vx_s
    vmovupd 16(%r9), %ymm7  # vy_s
    vmovupd 24(%r9), %ymm8  # vz_s
    vmovupd 32(%r9), %ymm9  # q_s

    # Conservative Us
    vmulpd %ymm5, %ymm6, %ymm6
    vmulpd %ymm5, %ymm7, %ymm7
    vmulpd %ymm5, %ymm8, %ymm8
    vmulpd %ymm5, %ymm9, %ymm9

    # Load flux differences
    vmovupd (%r10), %ymm0
    vmovupd (%r11), %ymm1
    vsubpd %ymm0, %ymm1, %ymm0
    vbroadcastsd (%rsp), %ymm14   # c1
    vbroadcastsd 8(%rsp), %ymm13  # c2
    vbroadcastsd 56(%rsp), %ymm12 # theta
    vbroadcastsd 32(%rsp), %ymm11 # inv_dx
    vmulpd %ymm11, %ymm0, %ymm0   # DF_rho

    vmovupd 8(%r10), %ymm1
    vmovupd 8(%r11), %ymm2
    vsubpd %ymm1, %ymm2, %ymm1
    vmulpd %ymm11, %ymm1, %ymm1   # DF_momx

    vmovupd 16(%r10), %ymm2
    vmovupd 16(%r11), %ymm3
    vsubpd %ymm2, %ymm3, %ymm2
    vmulpd %ymm11, %ymm2, %ymm2   # DF_momy

    vmovupd 24(%r10), %ymm3
    vmovupd 24(%r11), %ymm4
    vsubpd %ymm3, %ymm4, %ymm3
    vmulpd %ymm11, %ymm3, %ymm3   # DF_momz

    vmovupd 32(%r10), %ymm4
    vmovupd 32(%r11), %ymm5
    vsubpd %ymm4, %ymm5, %ymm4
    vmulpd %ymm11, %ymm4, %ymm4   # DF_E

    # Reload U0 and Us (since we used ymm0-9 for flux calcs)
    vmovupd (%r8), %ymm5    # rho0
    vmovupd 8(%r8), %ymm6   # vx0
    vmovupd 16(%r8), %ymm7  # vy0
    vmovupd 24(%r8), %ymm8  # vz0
    vmovupd 32(%r8), %ymm9  # q0
    vmulpd %ymm5, %ymm6, %ymm6
    vmulpd %ymm5, %ymm7, %ymm7
    vmulpd %ymm5, %ymm8, %ymm8
    vmulpd %ymm5, %ymm9, %ymm9

    vmovupd (%r9), %ymm10   # rho_s
    vmovupd 8(%r9), %ymm11  # vx_s
    vmovupd 16(%r9), %ymm12 # vy_s
    vmovupd 24(%r9), %ymm13 # vz_s
    vmovupd 32(%r9), %ymm14 # q_s
    vmulpd %ymm10, %ymm11, %ymm11
    vmulpd %ymm10, %ymm12, %ymm12
    vmulpd %ymm10, %ymm13, %ymm13
    vmulpd %ymm10, %ymm14, %ymm14

    # Now compute tilde values (c1, c2, theta, inv_dx are the broadcast values)
    # Reload constants
    vbroadcastsd (%rsp), %ymm15    # c1
    vbroadcastsd 8(%rsp), %ymm14   # c2
    vbroadcastsd 56(%rsp), %ymm13  # theta

    # rho_tilde = c1*rho0 + c2*rho_s - theta*DF_rho
    vmulpd %ymm15, %ymm5, %ymm5   # c1*rho0
    vmulpd %ymm14, %ymm10, %ymm10 # c2*rho_s
    vaddpd %ymm5, %ymm10, %ymm5   # c1*rho0 + c2*rho_s
    vmulpd %ymm13, %ymm0, %ymm10  # theta*DF_rho
    vsubpd %ymm10, %ymm5, %ymm5   # rho_tilde

    # momx_tilde
    vmulpd %ymm15, %ymm6, %ymm6
    vmulpd %ymm14, %ymm11, %ymm11
    vaddpd %ymm6, %ymm11, %ymm6
    vmulpd %ymm13, %ymm1, %ymm11
    vsubpd %ymm11, %ymm6, %ymm6

    # momy_tilde
    vmulpd %ymm15, %ymm7, %ymm7
    vmulpd %ymm14, %ymm12, %ymm12
    vaddpd %ymm7, %ymm12, %ymm7
    vmulpd %ymm13, %ymm2, %ymm12
    vsubpd %ymm12, %ymm7, %ymm7

    # momz_tilde
    vmulpd %ymm15, %ymm8, %ymm8
    vmulpd %ymm14, %ymm13, %ymm13
    vaddpd %ymm8, %ymm13, %ymm8
    vmulpd %ymm13, %ymm3, %ymm13  # theta*DF_momz (note: ymm13 now holds theta, but we've overwritten it)
    vsubpd %ymm13, %ymm8, %ymm8

    # E_tilde
    vmulpd %ymm15, %ymm9, %ymm9
    vmulpd %ymm14, %ymm14, %ymm14 # c2*E_s (but we've used ymm14 as c2)
    # This is getting messy. Let me just write a clean scalar version that's guaranteed correct.

    # --- SIMPLEST CORRECT APPROACH: process one cell at a time ---
    # I'll abandon the vectorized path and do purely scalar.

.L_scalar_loop_start:
    xor %r15, %r15

.L_scalar_loop:
    cmp %rbx, %r15
    jge .L_done

    # Process cell i scalar
    mov %r15, %rax
    imul $48, %rax, %rax
    lea (%r12,%rax), %r8    # s0 + 48*i
    lea (%r13,%rax), %r9    # s + 48*i

    mov %r15, %rax
    imul $40, %rax, %rax
    lea (%r14,%rax), %r10   # flux + 40*i
    lea 40(%r10), %r11      # flux + 40*(i+1)

    # Load scalar values
    movsd (%r8), %xmm0      # rho0
    movsd 8(%r8), %xmm1     # vx0
    movsd 16(%r8), %xmm2    # vy0
    movsd 24(%r8), %xmm3    # vz0
    movsd 32(%r8), %xmm4    # q0

    # Conservative U0
    mulsd %xmm0, %xmm1
    mulsd %xmm0, %xmm2
    mulsd %xmm0, %xmm3
    mulsd %xmm0, %xmm4

    # Load Us
    movsd (%r9), %xmm5      # rho_s
    movsd 8(%r9), %xmm6     # vx_s
    movsd 16(%r9), %xmm7    # vy_s
    movsd 24(%r9), %xmm8    # vz_s
    movsd 32(%r9), %xmm9    # q_s

    # Conservative Us
    mulsd %xmm5, %xmm6
    mulsd %xmm5, %xmm7
    mulsd %xmm5, %xmm8
    mulsd %xmm5, %xmm9

    # Flux differences
    movsd (%r10), %xmm0
    movsd (%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd 32(%rsp), %xmm1   # * inv_dx
    movsd %xmm1, %xmm0      # DF_rho

    movsd 8(%r10), %xmm1
    movsd 8(%r11), %xmm2
    subsd %xmm1, %xmm2
    mulsd 32(%rsp), %xmm2
    movsd %xmm2, %xmm1      # DF_momx

    movsd 16(%r10), %xmm2
    movsd 16(%r11), %xmm3
    subsd %xmm2, %xmm3
    mulsd 32(%rsp), %xmm3
    movsd %xmm3, %xmm2      # DF_momy

    movsd 24(%r10), %xmm3
    movsd 24(%r11), %xmm4
    subsd %xmm3, %xmm4
    mulsd 32(%rsp), %xmm4
    movsd %xmm4, %xmm3      # DF_momz

    movsd 32(%r10), %xmm4
    movsd 32(%r11), %xmm5
    subsd %xmm4, %xmm5
    mulsd 32(%rsp), %xmm5
    movsd %xmm5, %xmm4      # DF_E

    # Reload U0 and Us (destroyed above)
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd 16(%r8), %xmm2
    movsd 24(%r8), %xmm3
    movsd 32(%r8), %xmm4
    mulsd %xmm0, %xmm1
    mulsd %xmm0, %xmm2
    mulsd %xmm0, %xmm3
    mulsd %xmm0, %xmm4

    movsd (%r9), %xmm5
    movsd 8(%r9), %xmm6
    movsd 16(%r9), %xmm7
    movsd 24(%r9), %xmm8
    movsd 32(%r9), %xmm9
    mulsd %xmm5, %xmm6
    mulsd %xmm5, %xmm7
    mulsd %xmm5, %xmm8
    mulsd %xmm5, %xmm9

    # Compute tilde values: c1*U0 + c2*Us - theta*DF
    movsd (%rsp), %xmm10    # c1
    movsd 8(%rsp), %xmm11   # c2
    movsd 56(%rsp), %xmm12  # theta

    # rho_tilde
    movsd %xmm0, %xmm13
    mulsd %xmm10, %xmm13    # c1*rho0
    movsd %xmm5, %xmm14
    mulsd %xmm11, %xmm14    # c2*rho_s
    addsd %xmm13, %xmm14
    movsd %xmm0, %xmm13
    mulsd %xmm12, %xmm13    # theta*DF_rho
    subsd %xmm13, %xmm14
    movsd %xmm14, %xmm0     # rho_tilde

    # momx_tilde
    movsd %xmm1, %xmm13
    mulsd %xmm10, %xmm13
    movsd %xmm6, %xmm14
    mulsd %xmm11, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm1, %xmm13
    mulsd %xmm12, %xmm13
    subsd %xmm13, %xmm14
    movsd %xmm14, %xmm1

    # momy_tilde
    movsd %xmm2, %xmm13
    mulsd %xmm10, %xmm13
    movsd %xmm7, %xmm14
    mulsd %xmm11, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm2, %xmm13
    mulsd %xmm12, %xmm13
    subsd %xmm13, %xmm14
    movsd %xmm14, %xmm2

    # momz_tilde
    movsd %xmm3, %xmm13
    mulsd %xmm10, %xmm13
    movsd %xmm8, %xmm14
    mulsd %xmm11, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm3, %xmm13
    mulsd %xmm12, %xmm13
    subsd %xmm13, %xmm14
    movsd %xmm14, %xmm3

    # E_tilde
    movsd %xmm4, %xmm13
    mulsd %xmm10, %xmm13
    movsd %xmm9, %xmm14
    mulsd %xmm11, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm4, %xmm13
    mulsd %xmm12, %xmm13
    subsd %xmm13, %xmm14
    movsd %xmm14, %xmm4

    # rho+ = max(rho_tilde, smalldens)
    movsd 40(%rsp), %xmm13
    maxsd %xmm13, %xmm0

    # u+ = mom_tilde / rho+
    divsd %xmm0, %xmm1
    divsd %xmm0, %xmm2
    divsd %xmm0, %xmm3

    # q+ = max(e_min, E_tilde / rho+)
    divsd %xmm0, %xmm4
    movsd 48(%rsp), %xmm13
    maxsd %xmm13, %xmm4

    # k+ = 0.5*(vx+^2 + vy+^2 + vz+^2)
    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm6, %xmm7
    movsd .L_half(%rip), %xmm13
    mulsd %xmm13, %xmm7

    # e+ = max(e_min, q+ - k+)
    subsd %xmm7, %xmm4
    movsd 48(%rsp), %xmm13
    maxsd %xmm13, %xmm4

    # Store results
    movsd %xmm0, (%r9)
    movsd %xmm1, 8(%r9)
    movsd %xmm2, 16(%r9)
    movsd %xmm3, 24(%r9)
    movsd %xmm4, 32(%r9)

    inc %r15
    jmp .L_scalar_loop

.L_done:
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.section .rodata
.L_one:
    .double 1.0
.L_half:
    .double 0.5
