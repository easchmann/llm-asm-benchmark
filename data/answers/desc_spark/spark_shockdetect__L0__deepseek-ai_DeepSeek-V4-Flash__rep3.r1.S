    .text
    .globl spark_shockdetect

# spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

spark_shockdetect:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Save arguments
    movq    %rdi, -8(%rbp)      # n
    movq    %rsi, -16(%rbp)     # q
    movsd   %xmm0, -24(%rbp)    # tiny
    movq    %rdx, -32(%rbp)     # shock

    # Loop i = 0 .. n-1
    xorl    %r12d, %r12d        # i
loop_i:
    cmpq    -8(%rbp), %r12
    jge     done

    # --- Compute minp and minc over ii = i-1, i, i+1 ---
    movsd   .Ldbl_max(%rip), %xmm13   # minp = DBL_MAX
    movsd   .Ldbl_max(%rip), %xmm14   # minc = DBL_MAX

    movq    %r12, %r13
    decq    %r13                # ii = i-1
    movq    %r12, %r14
    incq    %r14                # ii = i+1

    # ii = i-1
    movq    %r13, %rax
    leaq    56(,%rax,8), %rax   # (i+1)*56
    addq    -16(%rbp), %rax
    movsd   32(%rax), %xmm0     # PRES
    comisd  %xmm0, %xmm13
    jbe     skip_minp1
    movsd   %xmm0, %xmm13
skip_minp1:
    # sound(q, i-1)
    movsd   0(%rax), %xmm0      # DENS
    movsd   -24(%rbp), %xmm1    # tiny
    comisd  %xmm1, %xmm0
    ja      dens_ok1
    movsd   %xmm1, %xmm0
dens_ok1:
    movsd   40(%rax), %xmm2     # GAMC
    movsd   32(%rax), %xmm3     # PRES
    mulsd   %xmm3, %xmm2
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm0
    comisd  %xmm0, %xmm14
    jbe     skip_minc1
    movsd   %xmm0, %xmm14
skip_minc1:

    # ii = i
    movq    %r12, %rax
    leaq    56(,%rax,8), %rax
    addq    -16(%rbp), %rax
    movsd   32(%rax), %xmm0
    comisd  %xmm0, %xmm13
    jbe     skip_minp2
    movsd   %xmm0, %xmm13
skip_minp2:
    movsd   0(%rax), %xmm0
    movsd   -24(%rbp), %xmm1
    comisd  %xmm1, %xmm0
    ja      dens_ok2
    movsd   %xmm1, %xmm0
dens_ok2:
    movsd   40(%rax), %xmm2
    movsd   32(%rax), %xmm3
    mulsd   %xmm3, %xmm2
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm0
    comisd  %xmm0, %xmm14
    jbe     skip_minc2
    movsd   %xmm0, %xmm14
skip_minc2:

    # ii = i+1
    movq    %r14, %rax
    leaq    56(,%rax,8), %rax
    addq    -16(%rbp), %rax
    movsd   32(%rax), %xmm0
    comisd  %xmm0, %xmm13
    jbe     skip_minp3
    movsd   %xmm0, %xmm13
skip_minp3:
    movsd   0(%rax), %xmm0
    movsd   -24(%rbp), %xmm1
    comisd  %xmm1, %xmm0
    ja      dens_ok3
    movsd   %xmm1, %xmm0
dens_ok3:
    movsd   40(%rax), %xmm2
    movsd   32(%rax), %xmm3
    mulsd   %xmm3, %xmm2
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm0
    comisd  %xmm0, %xmm14
    jbe     skip_minc3
    movsd   %xmm0, %xmm14
skip_minc3:

    # --- Compute divv, gradp ---
    # divv = 0.5 * (Q(i+1,VELX) - Q(i-1,VELX))
    movq    %r14, %rax
    leaq    56(,%rax,8), %rax
    addq    -16(%rbp), %rax
    movsd   8(%rax), %xmm0      # Q(i+1, VELX)
    movq    %r13, %rax
    leaq    56(,%rax,8), %rax
    addq    -16(%rbp), %rax
    movsd   8(%rax), %xmm1      # Q(i-1, VELX)
    subsd   %xmm1, %xmm0
    mulsd   .Ldbl_half(%rip), %xmm0
    movsd   %xmm0, -40(%rbp)    # divv

    # gradp = |0.5 * (Q(i+1,PRES) - Q(i-1,PRES))|
    movq    %r14, %rax
    leaq    56(,%rax,8), %rax
    addq    -16(%rbp), %rax
    movsd   32(%rax), %xmm0
    movq    %r13, %rax
    leaq    56(,%rax,8), %rax
    addq    -16(%rbp), %rax
    movsd   32(%rax), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   .Ldbl_half(%rip), %xmm0
    xorpd   .Lsign_mask(%rip), %xmm0
    movsd   %xmm0, -48(%rbp)    # gradp = abs(...)

    # --- Conditions ---
    # 0.5 * minp
    movsd   %xmm13, %xmm0
    mulsd   .Ldbl_half(%rip), %xmm0
    movsd   -48(%rbp), %xmm1
    comisd  %xmm0, %xmm1
    jb      set_zero            # gradp < 0.5*minp

    # -(0.1 * minc) >= divv
    movsd   %xmm14, %xmm0
    mulsd   .Ldbl_tenth(%rip), %xmm0
    xorpd   .Lsign_mask(%rip), %xmm0
    movsd   -40(%rbp), %xmm1
    comisd  %xmm0, %xmm1
    ja      set_zero            # divv > -0.1*minc

    # true
    movq    -32(%rbp), %rdx
    movq    %r12, %rax
    imulq   $8, %rax
    leaq    (%rdx,%rax), %rcx
    movq    $1, (%rcx)
    jmp     next_i

set_zero:
    movq    -32(%rbp), %rdx
    movq    %r12, %rax
    imulq   $8, %rax
    leaq    (%rdx,%rax), %rcx
    movq    $0, (%rcx)

next_i:
    incq    %r12
    jmp     loop_i

done:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
    .align 16
.Ldbl_max:  .quad 0x7FEFFFFFFFFFFFFF   # DBL_MAX
.Ldbl_half: .double 0.5
.Ldbl_tenth:.double 0.1
.Lsign_mask:.quad 0x8000000000000000
