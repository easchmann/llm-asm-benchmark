    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text
    .globl spark_riemann
    .type spark_riemann, @function
spark_riemann:
    # rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $592, %rsp

    movq %rdx, %r12          # r12 = qp (left-face pointer, face f)
    movq %rsi, %r13
    addq $56, %r13            # r13 = qm+56 (right-face pointer, face f+1)
    movq %rcx, %r14           # r14 = shock + 8*f  (shock left)
    movq %r9, %r15            # r15 = flux + 40*f
    movq %rdi, %rbx
    incq %rbx                 # rbx = n+1 (iteration count)
    movsd %xmm0, %xmm15       # keep tiny alive across whole loop

.Lloop:
    testq %rbx, %rbx
    jz .Ldone

    # ---------------- tiny checks ----------------
    movsd (%r12), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .Lskip1
    comisd %xmm15, %xmm0
    jae .Lskip1
    jmp .Lzero_flux
.Lskip1:
    movsd (%r13), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .Lskip2
    comisd %xmm15, %xmm0
    jae .Lskip2
    jmp .Lzero_flux
.Lskip2:
    movsd 32(%r12), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .Lskip3
    comisd %xmm15, %xmm0
    jae .Lskip3
    jmp .Lzero_flux
.Lskip3:
    movsd 32(%r13), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .Lskip4
    comisd %xmm15, %xmm0
    jae .Lskip4
    jmp .Lzero_flux
.Lskip4:

    # ---------------- sound speeds ----------------
    movsd 40(%r12), %xmm0
    mulsd 32(%r12), %xmm0
    divsd (%r12), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)        # csL

    movsd 40(%r13), %xmm0
    mulsd 32(%r13), %xmm0
    divsd (%r13), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)        # csR

    # ---------------- EL ----------------
    movsd 8(%r12), %xmm1
    mulsd 8(%r12), %xmm1
    movsd 16(%r12), %xmm2
    mulsd 16(%r12), %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r12), %xmm2
    mulsd 24(%r12), %xmm2
    addsd %xmm2, %xmm1
    mulsd (%r12), %xmm1
    mulsd .Lhalf(%rip), %xmm1
    addsd 48(%r12), %xmm1
    movsd %xmm1, 128(%rsp)        # EL

    # ---------------- ER ----------------
    movsd 8(%r13), %xmm1
    mulsd 8(%r13), %xmm1
    movsd 16(%r13), %xmm2
    mulsd 16(%r13), %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r13), %xmm2
    mulsd 24(%r13), %xmm2
    addsd %xmm2, %xmm1
    mulsd (%r13), %xmm1
    mulsd .Lhalf(%rip), %xmm1
    addsd 48(%r13), %xmm1
    movsd %xmm1, 136(%rsp)        # ER

    # ---------------- UL / FL ----------------
    movsd (%r12), %xmm0
    movsd %xmm0, 160(%rsp)        # UL0

    movsd %xmm0, %xmm1
    mulsd 8(%r12), %xmm1          # UL1 = rhoL*uL
    movsd %xmm1, 168(%rsp)
    movsd %xmm1, 240(%rsp)        # FL0

    movsd %xmm0, %xmm2
    mulsd 16(%r12), %xmm2
    movsd %xmm2, 176(%rsp)        # UL2

    movsd %xmm0, %xmm3
    mulsd 24(%r12), %xmm3
    movsd %xmm3, 184(%rsp)        # UL3

    movsd 128(%rsp), %xmm4
    movsd %xmm4, 192(%rsp)        # UL4 = EL

    movsd %xmm1, %xmm5
    mulsd 8(%r12), %xmm5
    addsd 32(%r12), %xmm5
    movsd %xmm5, 248(%rsp)        # FL1

    movsd %xmm1, %xmm6
    mulsd 16(%r12), %xmm6
    movsd %xmm6, 256(%rsp)        # FL2

    movsd %xmm1, %xmm7
    mulsd 24(%r12), %xmm7
    movsd %xmm7, 264(%rsp)        # FL3

    movsd 128(%rsp), %xmm8
    addsd 32(%r12), %xmm8
    mulsd 8(%r12), %xmm8
    movsd %xmm8, 272(%rsp)        # FL4

    # ---------------- UR / FR ----------------
    movsd (%r13), %xmm0
    movsd %xmm0, 200(%rsp)        # UR0

    movsd %xmm0, %xmm1
    mulsd 8(%r13), %xmm1
    movsd %xmm1, 208(%rsp)
    movsd %xmm1, 280(%rsp)        # FR0

    movsd %xmm0, %xmm2
    mulsd 16(%r13), %xmm2
    movsd %xmm2, 216(%rsp)

    movsd %xmm0, %xmm3
    mulsd 24(%r13), %xmm3
    movsd %xmm3, 224(%rsp)

    movsd 136(%rsp), %xmm4
    movsd %xmm4, 232(%rsp)

    movsd %xmm1, %xmm5
    mulsd 8(%r13), %xmm5
    addsd 32(%r13), %xmm5
    movsd %xmm5, 288(%rsp)

    movsd %xmm1, %xmm6
    mulsd 16(%r13), %xmm6
    movsd %xmm6, 296(%rsp)

    movsd %xmm1, %xmm7
    mulsd 24(%r13), %xmm7
    movsd %xmm7, 304(%rsp)

    movsd 136(%rsp), %xmm8
    addsd 32(%r13), %xmm8
    mulsd 8(%r13), %xmm8
    movsd %xmm8, 312(%rsp)

    # ---------------- SL, SR ----------------
    movsd 8(%r12), %xmm0
    subsd 112(%rsp), %xmm0
    movsd 8(%r13), %xmm1
    subsd 120(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 144(%rsp)        # SL

    movsd 8(%r12), %xmm0
    addsd 112(%rsp), %xmm0
    movsd 8(%r13), %xmm1
    addsd 120(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 152(%rsp)        # SR

    # ---------------- choose solver ----------------
    testq %r8, %r8
    jz .Lhllc
    movq (%r14), %rax
    orq 8(%r14), %rax
    jz .Lhllc

    # ================= HLLE =================
    movsd 144(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lhlle_FL
    movsd 152(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .Lhlle_FR

    movsd 144(%rsp), %xmm10
    movsd 152(%rsp), %xmm11
    movsd %xmm11, %xmm12
    subsd %xmm10, %xmm12          # SR-SL
    movsd %xmm11, %xmm13
    mulsd %xmm10, %xmm13           # SR*SL

    movsd 240(%rsp), %xmm0
    mulsd %xmm11, %xmm0
    movsd 280(%rsp), %xmm1
    mulsd %xmm10, %xmm1
    subsd %xmm1, %xmm0
    movsd 200(%rsp), %xmm2
    subsd 160(%rsp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 520(%rsp)

    movsd 248(%rsp), %xmm0
    mulsd %xmm11, %xmm0
    movsd 288(%rsp), %xmm1
    mulsd %xmm10, %xmm1
    subsd %xmm1, %xmm0
    movsd 208(%rsp), %xmm2
    subsd 168(%rsp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 528(%rsp)

    movsd 256(%rsp), %xmm0
    mulsd %xmm11, %xmm0
    movsd 296(%rsp), %xmm1
    mulsd %xmm10, %xmm1
    subsd %xmm1, %xmm0
    movsd 216(%rsp), %xmm2
    subsd 176(%rsp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 536(%rsp)

    movsd 264(%rsp), %xmm0
    mulsd %xmm11, %xmm0
    movsd 304(%rsp), %xmm1
    mulsd %xmm10, %xmm1
    subsd %xmm1, %xmm0
    movsd 224(%rsp), %xmm2
    subsd 184(%rsp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 544(%rsp)

    movsd 272(%rsp), %xmm0
    mulsd %xmm11, %xmm0
    movsd 312(%rsp), %xmm1
    mulsd %xmm10, %xmm1
    subsd %xmm1, %xmm0
    movsd 232(%rsp), %xmm2
    subsd 192(%rsp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 552(%rsp)

    jmp .Lstore_done

.Lhlle_FL:
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 520(%rsp)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 528(%rsp)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 536(%rsp)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 544(%rsp)
    movsd 272(%rsp), %xmm0
    movsd %xmm0, 552(%rsp)
    jmp .Lstore_done

.Lhlle_FR:
    movsd 280(%rsp), %xmm0
    movsd %xmm0, 520(%rsp)
    movsd 288(%rsp), %xmm0
    movsd %xmm0, 528(%rsp)
    movsd 296(%rsp), %xmm0
    movsd %xmm0, 536(%rsp)
    movsd 304(%rsp), %xmm0
    movsd %xmm0, 544(%rsp)
    movsd 312(%rsp), %xmm0
    movsd %xmm0, 552(%rsp)
    jmp .Lstore_done

    # ================= HLLC =================
.Lhllc:
    movsd 144(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhllc_FL

    movsd 152(%rsp), %xmm0
    subsd 8(%r13), %xmm0          # tR = SR-uR
    movsd 144(%rsp), %xmm1
    subsd 8(%r12), %xmm1          # tL = SL-uL

    movsd (%r13), %xmm2
    mulsd 8(%r13), %xmm2
    mulsd %xmm0, %xmm2             # term1 = rhoR*uR*tR

    movsd (%r12), %xmm3
    mulsd 8(%r12), %xmm3
    mulsd %xmm1, %xmm3              # term2 = rhoL*uL*tL

    subsd %xmm3, %xmm2
    addsd 32(%r12), %xmm2
    subsd 32(%r13), %xmm2            # num

    movsd (%r13), %xmm4
    mulsd %xmm0, %xmm4
    movsd (%r12), %xmm5
    mulsd %xmm1, %xmm5
    subsd %xmm5, %xmm4                # den

    divsd %xmm4, %xmm2                 # qs
    movsd %xmm2, 320(%rsp)

    movsd %xmm2, %xmm0
    subsd 8(%r12), %xmm0
    mulsd %xmm1, %xmm0
    mulsd (%r12), %xmm0
    addsd 32(%r12), %xmm0
    movsd %xmm0, 328(%rsp)             # ps

    movsd 320(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhllc_useL

    movsd 152(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae .Lhllc_useR

    movsd 280(%rsp), %xmm0
    movsd %xmm0, 520(%rsp)
    movsd 288(%rsp), %xmm0
    movsd %xmm0, 528(%rsp)
    movsd 296(%rsp), %xmm0
    movsd %xmm0, 536(%rsp)
    movsd 304(%rsp), %xmm0
    movsd %xmm0, 544(%rsp)
    movsd 312(%rsp), %xmm0
    movsd %xmm0, 552(%rsp)
    jmp .Lstore_done

.Lhllc_FL:
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 520(%rsp)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 528(%rsp)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 536(%rsp)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 544(%rsp)
    movsd 272(%rsp), %xmm0
    movsd %xmm0, 552(%rsp)
    jmp .Lstore_done

.Lhllc_useL:
    movsd 144(%rsp), %xmm10        # S = SL
    movsd 320(%rsp), %xmm11        # qs
    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12            # denom = S-qs
    movsd %xmm10, %xmm13
    subsd 8(%r12), %xmm13            # S-u
    divsd %xmm12, %xmm13              # r

    movsd (%r12), %xmm14
    mulsd %xmm13, %xmm14               # rho*r
    movsd %xmm14, 480(%rsp)

    movsd %xmm14, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, 488(%rsp)

    movsd %xmm14, %xmm0
    mulsd 16(%r12), %xmm0
    movsd %xmm0, 496(%rsp)

    movsd %xmm14, %xmm0
    mulsd 24(%r12), %xmm0
    movsd %xmm0, 504(%rsp)

    movsd 128(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    movsd 328(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    movsd 32(%r12), %xmm2
    mulsd 8(%r12), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 512(%rsp)

    movsd 480(%rsp), %xmm0
    subsd 160(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    addsd 240(%rsp), %xmm0
    movsd %xmm0, 520(%rsp)

    movsd 488(%rsp), %xmm0
    subsd 168(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    addsd 248(%rsp), %xmm0
    movsd %xmm0, 528(%rsp)

    movsd 496(%rsp), %xmm0
    subsd 176(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    addsd 256(%rsp), %xmm0
    movsd %xmm0, 536(%rsp)

    movsd 504(%rsp), %xmm0
    subsd 184(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    addsd 264(%rsp), %xmm0
    movsd %xmm0, 544(%rsp)

    movsd 512(%rsp), %xmm0
    subsd 192(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    addsd 272(%rsp), %xmm0
    movsd %xmm0, 552(%rsp)

    jmp .Lstore_done

.Lhllc_useR:
    movsd 152(%rsp), %xmm10        # S = SR
    movsd 320(%rsp), %xmm11        # qs
    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12
    movsd %xmm10, %xmm13
    subsd 8(%r13), %xmm13
    divsd %xmm12, %xmm13

    movsd (%r13), %xmm14
    mulsd %xmm13, %xmm14
    movsd %xmm14, 480(%rsp)

    movsd %xmm14, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, 488(%rsp)

    movsd %xmm14, %xmm0
    mulsd 16(%r13), %xmm0
    movsd %xmm0, 496(%rsp)

    movsd %xmm14, %xmm0
    mulsd 24(%r13), %xmm0
    movsd %xmm0, 504(%rsp)

    movsd 136(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    movsd 328(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    movsd 32(%r13), %xmm2
    mulsd 8(%r13), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 512(%rsp)

    movsd 480(%rsp), %xmm0
    subsd 200(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    addsd 280(%rsp), %xmm0
    movsd %xmm0, 520(%rsp)

    movsd 488(%rsp), %xmm0
    subsd 208(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    addsd 288(%rsp), %xmm0
    movsd %xmm0, 528(%rsp)

    movsd 496(%rsp), %xmm0
    subsd 216(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    addsd 296(%rsp), %xmm0
    movsd %xmm0, 536(%rsp)

    movsd 504(%rsp), %xmm0
    subsd 224(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    addsd 304(%rsp), %xmm0
    movsd %xmm0, 544(%rsp)

    movsd 512(%rsp), %xmm0
    subsd 232(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    addsd 312(%rsp), %xmm0
    movsd %xmm0, 552(%rsp)

    jmp .Lstore_done

.Lzero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 520(%rsp)
    movsd %xmm0, 528(%rsp)
    movsd %xmm0, 536(%rsp)
    movsd %xmm0, 544(%rsp)
    movsd %xmm0, 552(%rsp)

.Lstore_done:
    movsd 520(%rsp), %xmm0
    movsd %xmm0, (%r15)
    movsd 528(%rsp), %xmm0
    movsd %xmm0, 8(%r15)
    movsd 536(%rsp), %xmm0
    movsd %xmm0, 16(%r15)
    movsd 544(%rsp), %xmm0
    movsd %xmm0, 24(%r15)
    movsd 552(%rsp), %xmm0
    movsd %xmm0, 32(%r15)

    addq $56, %r12
    addq $56, %r13
    addq $8, %r14
    addq $40, %r15
    decq %rbx
    jmp .Lloop

.Ldone:
    addq $592, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size spark_riemann, .-spark_riemann
