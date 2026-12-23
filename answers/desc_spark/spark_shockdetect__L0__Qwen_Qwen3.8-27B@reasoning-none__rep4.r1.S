    .file   "spark_shockdetect.s"
    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
    .p2align 4
spark_shockdetect:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10

    # System V ABI:
    # rdi = n (long)
    # rsi = q (const double *)
    # xmm0 = tiny (double)
    # rdx = shock (long *)

    movq    %rdi, %r15         # n
    movq    %rsi, %r14         # q
    movsd   %xmm0, %xmm15      # tiny
    movq    %rdx, %r13         # shock

    # Outer loop: for i = 0; i < n; i++
    movq    $0, %r12           # i

.Lcheck_done:
    cmpq    %r15, %r12
    jge     .Ldone

.Louter_loop:
    # For each i, compute minp and minc over ii = i-1, i, i+1

    # --- Cell ii = i-1 ---
    # Q(i-1, v) = q[7*(i-1+1) + v] = q[7*i + v]
    # byte offset = 56*i + 8*v
    leaq    (%r14,%r12,56), %rax
    movsd   (%rax), %xmm0          # DENS
    movsd   32(%rax), %xmm1        # PRES
    movsd   40(%rax), %xmm2        # GAMC

    # sound = sqrt(GAMC * PRES / max(DENS, tiny))
    # Compare DENS with tiny: use DENS if DENS > tiny, else tiny
    ucomisd %xmm15, %xmm0          # compares xmm0 (DENS) with tiny
    jae     .Luse_dens_a           # if DENS >= tiny, use DENS
    movsd   %xmm15, %xmm0          # else use tiny
.Luse_dens_a:
    mulsd   %xmm1, %xmm2           # GAMC * PRES
    divsd   %xmm0, %xmm2           # / max(DENS,tiny)
    sqrtsd  %xmm2, %xmm2           # c_a
    movsd   %xmm1, %xmm5           # p_a = PRES[i-1]
    movsd   %xmm2, %xmm6           # c_a

    # Initialize minp, minc
    movsd   %xmm5, %xmm7           # minp
    movsd   %xmm6, %xmm8           # minc

    # --- Cell ii = i ---
    # Q(i, v) = q[7*(i+1) + v], offset = 56*(i+1) + 8*v
    leaq    1(%r12), %rax
    leaq    (%r14,%rax,56), %rax
    movsd   (%rax), %xmm0          # DENS
    movsd   32(%rax), %xmm1        # PRES
    movsd   40(%rax), %xmm2        # GAMC

    ucomisd %xmm15, %xmm0
    jae     .Luse_dens_b
    movsd   %xmm15, %xmm0
.Luse_dens_b:
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm2           # c_b
    # p_b = xmm1, c_b = xmm2

    # minp = min(minp, p_b), minc = min(minc, c_b)
    minsd   %xmm1, %xmm7
    minsd   %xmm2, %xmm8

    # --- Cell ii = i+1 ---
    # Q(i+1, v) = q[7*(i+2) + v], offset = 56*(i+2) + 8*v
    leaq    2(%r12), %rax
    leaq    (%r14,%rax,56), %rax
    movsd   (%rax), %xmm0          # DENS
    movsd   32(%rax), %xmm1        # PRES
    movsd   40(%rax), %xmm2        # GAMC

    ucomisd %xmm15, %xmm0
    jae     .Luse_dens_c
    movsd   %xmm15, %xmm0
.Luse_dens_c:
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm2           # c_c
    # p_c = xmm1, c_c = xmm2

    minsd   %xmm1, %xmm7
    minsd   %xmm2, %xmm8

    # Now compute divv and gradp

    # divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # Q(i+1, VELX): offset = 56*(i+2) + 8*1 = 56*(i+2) + 8
    # Q(i-1, VELX): offset = 56*i + 8
    leaq    (%r14,%r12,56), %rax
    addq    $8, %rax
    movsd   (%rax), %xmm9          # VELX[i-1]

    leaq    2(%r12), %rax
    leaq    (%r14,%rax,56), %rax
    addq    $8, %rax
    movsd   (%rax), %xmm10         # VELX[i+1]

    subsd   %xmm9, %xmm10          # VELX[i+1] - VELX[i-1]
    movq    $0x3FE0000000000000, %xmm11
    mulsd   %xmm11, %xmm10         # divv

    # gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    # Q(i+1, PRES): offset = 56*(i+2) + 8*4 = 56*(i+2) + 32
    # Q(i-1, PRES): offset = 56*i + 32
    leaq    (%r14,%r12,56), %rax
    addq    $32, %rax
    movsd   (%rax), %xmm9          # PRES[i-1]

    leaq    2(%r12), %rax
    leaq    (%r14,%rax,56), %rax
    addq    $32, %rax
    movsd   (%rax), %xmm12         # PRES[i+1]

    subsd   %xmm9, %xmm12          # PRES[i+1] - PRES[i-1]
    movq    $0x3FE0000000000000, %xmm11
    mulsd   %xmm11, %xmm12         # 0.5 * (PRES[i+1] - PRES[i-1])

    # gradp = abs(gradp)
    movq    $0x7FFFFFFFFFFFFFFF, %xmm11
    andpd   %xmm11, %xmm12         # abs

    # Condition 1: gradp >= 0.5 * minp
    movq    $0x3FE0000000000000, %xmm11
    mulsd   %xmm7, %xmm11          # 0.5 * minp

    comisd  %xmm11, %xmm12
    jb      .Lcond_fail

    # Condition 2: -(0.1 * minc) >= divv
    # 0.1 = 0x3FB999999999999A
    movq    $0x3FB999999999999A, %xmm11
    mulsd   %xmm8, %xmm11          # 0.1 * minc
    xorpd   %xmm11, %xmm11         # -0.1 * minc

    comisd  %xmm10, %xmm11
    jb      .Lcond_fail

    # Both conditions true
    movq    $1, (%r13,%r12,8)
    jmp     .Lnext_iter

.Lcond_fail:
    movq    $0, (%r13,%r12,8)

.Lnext_iter:
    addq    $1, %r12
    jmp     .Lcheck_done

.Ldone:
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size spark_shockdetect, .-spark_shockdetect
    .section .note.GNU-stack,"",@progbits
