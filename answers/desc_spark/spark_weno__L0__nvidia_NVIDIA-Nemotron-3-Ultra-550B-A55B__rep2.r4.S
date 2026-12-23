.section .rodata
c_13_12: .double 1.0833333333333333
c_0_25:  .double 0.25
c_1:     .double 1.0
c_1e_36: .double 1e-36
c_0_1:   .double 0.1
c_0_6:   .double 0.6
c_0_3:   .double 0.3
c_2_6:   .double 0.3333333333333333
c_m7_6:  .double -1.1666666666666667
c_11_6:  .double 1.8333333333333333
c_m1_6:  .double -0.16666666666666666
c_5_6:   .double 0.8333333333333333
c_3:     .double 3.0
c_4:     .double 4.0
c_2:     .double 2.0
c_0:     .double 0.0
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.section .text
.globl spark_weno
.type spark_weno, @function
spark_weno:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Stack: 320 bytes for YMM6-15 + 8 bytes for temp (up_save) = 328.
    # Align to 16 bytes: 336.
    subq    $336, %rsp
    vmovdqu %ymm6,  0(%rsp)
    vmovdqu %ymm7,  32(%rsp)
    vmovdqu %ymm8,  64(%rsp)
    vmovdqu %ymm9,  96(%rsp)
    vmovdqu %ymm10, 128(%rsp)
    vmovdqu %ymm11, 160(%rsp)
    vmovdqu %ymm12, 192(%rsp)
    vmovdqu %ymm13, 224(%rsp)
    vmovdqu %ymm14, 256(%rsp)
    vmovdqu %ymm15, 288(%rsp)

    # Arguments:
    # rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres, rcx = qm, r8 = qp
    movq    %rdi, %r9         # r9 = n (loop counter)
    movq    %rsi, %r10        # r10 = q base (will become q + 112)
    movq    %rdx, %r13        # r13 = flat
    movq    %rcx, %r11        # r11 = qm base
    movq    %r8,  %r12        # r12 = qp base
    xorq    %rbx, %rbx        # rbx = i = 0
    vmovapd %xmm0, %xmm2      # xmm2 = smalldens
    vmovapd %xmm1, %xmm3      # xmm3 = smallpres

    # Adjust q base to point to cell 0 (i=0 center): q + 112
    addq    $112, %r10

.Loop_i:
    cmpq    %r9, %rbx
    jge     .End_loop_i

    # Load f = flat[i]
    movsd   (%r13,%rbx,8), %xmm0
    movsd   c_1(%rip), %xmm4
    vsubsd  %xmm0, %xmm4, %xmm1   # xmm1 = 1-f

    # Variable loop v = 0..6
    xorq    %rax, %rax
.Loop_v:
    cmpq    $7, %rax
    jge     .End_loop_v

    # offset = 8*v
    movq    %rax, %rdx
    shlq    $3, %rdx

    # Load s0..s4 from q (centered at r10)
    movsd   -112(%r10,%rdx), %xmm4   # s0
    movsd   -56(%r10,%rdx),  %xmm5   # s1
    movsd   (%r10,%rdx),     %xmm6   # s2
    movsd   56(%r10,%rdx),   %xmm7   # s3
    movsd   112(%r10,%rdx),  %xmm8   # s4

    # --- Compute b1, b2, b3 ---
    # b1
    vmulsd  c_2(%rip), %xmm5, %xmm9
    vsubsd  %xmm9, %xmm4, %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9
    vmulsd  c_4(%rip), %xmm5, %xmm10
    vsubsd  %xmm10, %xmm4, %xmm10
    vmulsd  c_3(%rip), %xmm6, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  c_13_12(%rip), %xmm9, %xmm9
    vmulsd  c_0_25(%rip), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9        # b1 in xmm9

    # b2
    vmulsd  c_2(%rip), %xmm6, %xmm10
    vsubsd  %xmm10, %xmm5, %xmm10
    vaddsd  %xmm7, %xmm10, %xmm10
    vsubsd  %xmm7, %xmm5, %xmm11
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  c_13_12(%rip), %xmm10, %xmm10
    vmulsd  c_0_25(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10      # b2 in xmm10

    # b3
    vmulsd  c_2(%rip), %xmm7, %xmm11
    vsubsd  %xmm11, %xmm6, %xmm11
    vaddsd  %xmm8, %xmm11, %xmm11
    vmulsd  c_3(%rip), %xmm6, %xmm12
    vmulsd  c_4(%rip), %xmm7, %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12
    vaddsd  %xmm8, %xmm12, %xmm12
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  %xmm12, %xmm12, %xmm12
    vmulsd  c_13_12(%rip), %xmm11, %xmm11
    vmulsd  c_0_25(%rip), %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11      # b3 in xmm11

    # tau = |b1 - b3|
    vsubsd  %xmm11, %xmm9, %xmm12
    vandpd  abs_mask(%rip), %xmm12, %xmm12

    # b1 = 1 + tau/(b1 + 1e-36)
    vaddsd  c_1e_36(%rip), %xmm9, %xmm13
    vdivsd  %xmm13, %xmm12, %xmm13
    vaddsd  c_1(%rip), %xmm13, %xmm9

    # b2 = 1 + tau/(b2 + 1e-36)
    vaddsd  c_1e_36(%rip), %xmm10, %xmm13
    vdivsd  %xmm13, %xmm12, %xmm13
    vaddsd  c_1(%rip), %xmm13, %xmm10

    # b3 = 1 + tau/(b3 + 1e-36)
    vaddsd  c_1e_36(%rip), %xmm11, %xmm13
    vdivsd  %xmm13, %xmm12, %xmm13
    vaddsd  c_1(%rip), %xmm13, %xmm11

    # --- up ---
    # term1_up = 2/6*s0 -7/6*s1 +11/6*s2
    vmulsd  c_2_6(%rip), %xmm4, %xmm12
    vmulsd  c_m7_6(%rip), %xmm5, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    vmulsd  c_11_6(%rip), %xmm6, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    # term2_up = -1/6*s1 +5/6*s2 +2/6*s3
    vmulsd  c_m1_6(%rip), %xmm5, %xmm13
    vmulsd  c_5_6(%rip), %xmm6, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vmulsd  c_2_6(%rip), %xmm7, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    # term3_up = 2/6*s2 +5/6*s3 -1/6*s4
    vmulsd  c_2_6(%rip), %xmm6, %xmm14
    vmulsd  c_5_6(%rip), %xmm7, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vmulsd  c_m1_6(%rip), %xmm8, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14

    # multiply by a1,a2,a3 and sum
    vmulsd  c_0_1(%rip), %xmm9, %xmm15
    vmulsd  %xmm15, %xmm12, %xmm12
    vmulsd  c_0_6(%rip), %xmm10, %xmm15
    vmulsd  %xmm15, %xmm13, %xmm13
    vmulsd  c_0_3(%rip), %xmm11, %xmm15
    vmulsd  %xmm15, %xmm14, %xmm14
    vaddsd  %xmm13, %xmm12, %xmm12
    vaddsd  %xmm14, %xmm12, %xmm12

    # inv = 1/(0.1*b1 + 0.6*b2 + 0.3*b3)
    vmulsd  c_0_1(%rip), %xmm9, %xmm15
    vmulsd  c_0_6(%rip), %xmm10, %xmm13
    vaddsd  %xmm13, %xmm15, %xmm15
    vmulsd  c_0_3(%rip), %xmm11, %xmm13
    vaddsd  %xmm13, %xmm15, %xmm15
    movsd   c_1(%rip), %xmm13
    vdivsd  %xmm15, %xmm13, %xmm15
    vmulsd  %xmm15, %xmm12, %xmm12

    # up = f*up + (1-f)*s2
    vmulsd  %xmm0, %xmm12, %xmm12
    vmulsd  %xmm1, %xmm6, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12   # up in xmm12

    # --- um ---
    # Save up to stack (temp slot at 320(%rsp))
    movsd   %xmm12, 320(%rsp)

    # term1_um = -1/6*s0 +5/6*s1 +2/6*s2
    vmulsd  c_m1_6(%rip), %xmm4, %xmm13
    vmulsd  c_5_6(%rip), %xmm5, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vmulsd  c_2_6(%rip), %xmm6, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    # term2_um = 2/6*s1 +5/6*s2 -1/6*s3
    vmulsd  c_2_6(%rip), %xmm5, %xmm14
    vmulsd  c_5_6(%rip), %xmm6, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vmulsd  c_m1_6(%rip), %xmm7, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    # term3_um = 11/6*s2 -7/6*s3 +2/6*s4
    vmulsd  c_11_6(%rip), %xmm6, %xmm15
    vmulsd  c_m7_6(%rip), %xmm7, %xmm12  # xmm12 free (up saved)
    vaddsd  %xmm12, %xmm15, %xmm15
    vmulsd  c_2_6(%rip), %xmm8, %xmm12
    vaddsd  %xmm12, %xmm15, %xmm15

    # multiply by a1_um=0.3*b1, a2_um=0.6*b2, a3_um=0.1*b3
    vmulsd  c_0_3(%rip), %xmm9, %xmm12
    vmulsd  %xmm12, %xmm13, %xmm13
    vmulsd  c_0_6(%rip), %xmm10, %xmm12
    vmulsd  %xmm12, %xmm14, %xmm14
    vmulsd  c_0_1(%rip), %xmm11, %xmm12
    vmulsd  %xmm12, %xmm15, %xmm15
    vaddsd  %xmm14, %xmm13, %xmm13
    vaddsd  %xmm15, %xmm13, %xmm13

    # inv = 1/(0.3*b1 + 0.6*b2 + 0.1*b3)
    vmulsd  c_0_3(%rip), %xmm9, %xmm12
    vmulsd  c_0_6(%rip), %xmm10, %xmm14
    vaddsd  %xmm14, %xmm12, %xmm12
    vmulsd  c_0_1(%rip), %xmm11, %xmm14
    vaddsd  %xmm14, %xmm12, %xmm12
    movsd   c_1(%rip), %xmm14
    vdivsd  %xmm12, %xmm14, %xmm12
    vmulsd  %xmm12, %xmm13, %xmm13

    # um = f*um + (1-f)*s2
    vmulsd  %xmm0, %xmm13, %xmm13
    vmulsd  %xmm1, %xmm6, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13   # um in xmm13

    # Reload up
    movsd   320(%rsp), %xmm12

    # Minmod condition: if (up - s2)*(s2 - um) <= 0 then up = s2, um = s2
    vsubsd  %xmm6, %xmm12, %xmm14   # up - s2
    vsubsd  %xmm13, %xmm6, %xmm15   # s2 - um
    vmulsd  %xmm15, %xmm14, %xmm14
    vucomisd c_0(%rip), %xmm14
    ja      .No_minmod
    movsd   %xmm6, %xmm12
    movsd   %xmm6, %xmm13
.No_minmod:

    # Store results
    movsd   %xmm12, (%r12,%rdx)   # qp
    movsd   %xmm13, (%r11,%rdx)   # qm

    incq    %rax
    jmp     .Loop_v

.End_loop_v:
    # Clamp density (v=0) and pressure (v=4) for qp and qm
    movsd   (%r12), %xmm14
    vmaxsd  %xmm2, %xmm14, %xmm14
    movsd   %xmm14, (%r12)
    movsd   (%r11), %xmm14
    vmaxsd  %xmm2, %xmm14, %xmm14
    movsd   %xmm14, (%r11)

    movsd   32(%r12), %xmm14
    vmaxsd  %xmm3, %xmm14, %xmm14
    movsd   %xmm14, 32(%r12)
    movsd   32(%r11), %xmm14
    vmaxsd  %xmm3, %xmm14, %xmm14
    movsd   %xmm14, 32(%r11)

    # Advance base pointers by 56 bytes (one cell)
    addq    $56, %r10
    addq    $56, %r11
    addq    $56, %r12
    incq    %rbx
    jmp     .Loop_i

.End_loop_i:
    # Restore YMM registers
    vmovdqu 0(%rsp), %ymm6
    vmovdqu 32(%rsp), %ymm7
    vmovdqu 64(%rsp), %ymm8
    vmovdqu 96(%rsp), %ymm9
    vmovdqu 128(%rsp), %ymm10
    vmovdqu 160(%rsp), %ymm11
    vmovdqu 192(%rsp), %ymm12
    vmovdqu 224(%rsp), %ymm13
    vmovdqu 256(%rsp), %ymm14
    vmovdqu 288(%rsp), %ymm15
    addq    $336, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spark_weno, .-spark_weno
