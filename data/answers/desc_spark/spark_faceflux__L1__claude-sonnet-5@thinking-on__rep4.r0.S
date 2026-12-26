# spark_faceflux - x86-64 AT&T syntax, SSE2 only
# void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                      double tiny, double smalldens, double smallpres,
#                      double cvisc, double *flux)

.section .rodata
.align 16
.Labs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.align 8
.Lone_c:     .double 1.0
.Lc1312:     .double 1.0833333333333333
.Lc025:      .double 0.25
.Ltwo_c:     .double 2.0
.Lfour_c:    .double 4.0
.Lthree_c:   .double 3.0
.Lfive_c:    .double 5.0
.Lseven_c:   .double 7.0
.Leleven_c:  .double 11.0
.Lsixth_c:   .double 0.16666666666666666
.Leps36:     .double 1e-36
.Leps99:     .double 1e-99
.Ld1r:       .double 0.1
.Ld2m:       .double 0.6
.Ld3r:       .double 0.3
.Ld1l:       .double 0.3
.Ld3l:       .double 0.1
.Lc085:      .double 0.85
.Linv010:    .double 10.0
.Lc075:      .double 0.75
.Linv050:    .double 2.0
.Lhalf_c:    .double 0.5

.text
.globl spark_faceflux
.type spark_faceflux,@function
spark_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # n
    mov %rsi, %r13          # q
    mov %r8,  %r14          # flux
    mov %rdx, %r10          # shock (temp)
    mov %rcx, %r11          # hybrid (temp)

    movapd %xmm0, %xmm4     # tiny
    movapd %xmm1, %xmm5     # smalldens
    movapd %xmm2, %xmm6     # smallpres
    movapd %xmm3, %xmm7     # cvisc

    lea 2(%r12), %rax        # cnt = n+2
    imul $120, %rax
    add $768, %rax
    add $15, %rax
    and $-16, %rax
    mov %rax, %r9             # save alloc amount
    sub %rax, %rsp

    mov %rsp, %rbx
    add $768, %rbx             # flat_buf
    lea 2(%r12), %rax
    lea (%rbx,%rax,8), %rbp       # right_buf
    imul $56, %rax
    lea (%rbp,%rax,1), %r15         # left_buf

    mov %r10, -16(%rbx)           # shock ptr
    mov %r11, -8(%rbx)             # hybrid
    mov %r9,  -24(%rbx)              # alloc amount

    #################### STAGE 1: flatten coefficient ####################
    mov $-1, %rcx
.Lflat_loop:
    cmp %r12, %rcx
    jg .Lflat_done

    movsd .Lone_c(%rip), %xmm0

    mov $-1, %r8
.Linner_j:
    lea (%rcx,%r8,1), %r9
    lea 4(%r9), %r10
    imul $56, %r10
    add %r13, %r10

    movsd 88(%r10), %xmm1
    movsd -24(%r10), %xmm2
    subsd %xmm2, %xmm1
    andpd .Labs_mask(%rip), %xmm1

    movsd 144(%r10), %xmm2
    movsd -80(%r10), %xmm3
    subsd %xmm3, %xmm2
    andpd .Labs_mask(%rip), %xmm2

    movsd .Leps99(%rip), %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm1, %xmm8
    divsd %xmm2, %xmm8

    movsd 40(%r10), %xmm9
    movsd 32(%r10), %xmm10
    mulsd %xmm10, %xmm9
    movsd %xmm1, %xmm11
    divsd %xmm9, %xmm11

    movsd .Lc085(%rip), %xmm12
    subsd %xmm8, %xmm12
    mulsd .Linv010(%rip), %xmm12
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm12
    movsd .Lone_c(%rip), %xmm13
    minsd %xmm13, %xmm12

    movsd 64(%r10), %xmm14
    movsd -48(%r10), %xmm15
    comisd %xmm15, %xmm14
    jae .Lno_z
    movsd .Lc075(%rip), %xmm1
    subsd %xmm11, %xmm1
    mulsd .Linv050(%rip), %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    movsd .Lone_c(%rip), %xmm2
    minsd %xmm2, %xmm1
    maxsd %xmm1, %xmm12
    jmp .Lz_done
.Lno_z:
    movsd .Lone_c(%rip), %xmm12
.Lz_done:
    minsd %xmm12, %xmm0

    inc %r8
    cmp $1, %r8
    jle .Linner_j

    lea 1(%rcx), %r9
    movsd %xmm0, (%rbx,%r9,8)

    inc %rcx
    jmp .Lflat_loop
.Lflat_done:

    #################### STAGE 2: left/right face states ####################
    mov $-1, %rcx
.Lstage2_loop:
    cmp %r12, %rcx
    jg .Lstage2_done

    lea 2(%rcx), %rax
    imul $56, %rax
    add %r13, %rax

    xor %r9, %r9
.Lk_loop:
    cmp $7, %r9
    jge .Lk_done

    lea (%rax,%r9,8), %r10

    movsd (%r10), %xmm0
    movsd 56(%r10), %xmm1
    movsd 112(%r10), %xmm2
    movsd 168(%r10), %xmm3
    movsd 224(%r10), %xmm8

    movsd %xmm0, %xmm9
    addsd %xmm2, %xmm9
    movsd %xmm1, %xmm15
    mulsd .Ltwo_c(%rip), %xmm15
    subsd %xmm15, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .Lc1312(%rip), %xmm9

    movsd %xmm0, %xmm10
    movsd %xmm1, %xmm15
    mulsd .Lfour_c(%rip), %xmm15
    subsd %xmm15, %xmm10
    movsd %xmm2, %xmm15
    mulsd .Lthree_c(%rip), %xmm15
    addsd %xmm15, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .Lc025(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, %xmm11

    movsd %xmm1, %xmm9
    addsd %xmm3, %xmm9
    movsd %xmm2, %xmm15
    mulsd .Ltwo_c(%rip), %xmm15
    subsd %xmm15, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .Lc1312(%rip), %xmm9

    movsd %xmm1, %xmm10
    subsd %xmm3, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .Lc025(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, %xmm12

    movsd %xmm2, %xmm9
    addsd %xmm8, %xmm9
    movsd %xmm3, %xmm15
    mulsd .Ltwo_c(%rip), %xmm15
    subsd %xmm15, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .Lc1312(%rip), %xmm9

    movsd %xmm2, %xmm10
    mulsd .Lthree_c(%rip), %xmm10
    movsd %xmm3, %xmm15
    mulsd .Lfour_c(%rip), %xmm15
    subsd %xmm15, %xmm10
    addsd %xmm8, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .Lc025(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, %xmm13

    movsd %xmm11, %xmm14
    subsd %xmm13, %xmm14
    andpd .Labs_mask(%rip), %xmm14

    movsd %xmm11, %xmm9
    addsd .Leps36(%rip), %xmm9
    movsd %xmm14, %xmm15
    divsd %xmm9, %xmm15
    movsd .Lone_c(%rip), %xmm9
    addsd %xmm15, %xmm9
    movsd %xmm9, %xmm11

    movsd %xmm12, %xmm9
    addsd .Leps36(%rip), %xmm9
    movsd %xmm14, %xmm15
    divsd %xmm9, %xmm15
    movsd .Lone_c(%rip), %xmm9
    addsd %xmm15, %xmm9
    movsd %xmm9, %xmm12

    movsd %xmm13, %xmm9
    addsd .Leps36(%rip), %xmm9
    movsd %xmm14, %xmm15
    divsd %xmm9, %xmm15
    movsd .Lone_c(%rip), %xmm9
    addsd %xmm15, %xmm9
    movsd %xmm9, %xmm13

    # right branch
    movsd %xmm11, %xmm9
    mulsd .Ld1r(%rip), %xmm9
    movsd %xmm9, %xmm14
    movsd %xmm12, %xmm9
    mulsd .Ld2m(%rip), %xmm9
    addsd %xmm9, %xmm14
    movsd %xmm13, %xmm9
    mulsd .Ld3r(%rip), %xmm9
    addsd %xmm9, %xmm14

    xorpd %xmm15, %xmm15

    movsd %xmm0, %xmm9
    mulsd .Ltwo_c(%rip), %xmm9
    movsd %xmm1, %xmm10
    mulsd .Lseven_c(%rip), %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm2, %xmm10
    mulsd .Leleven_c(%rip), %xmm10
    addsd %xmm10, %xmm9
    mulsd .Lsixth_c(%rip), %xmm9
    movsd %xmm11, %xmm10
    mulsd .Ld1r(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm15

    xorpd %xmm9, %xmm9
    subsd %xmm1, %xmm9
    movsd %xmm2, %xmm10
    mulsd .Lfive_c(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm3, %xmm10
    mulsd .Ltwo_c(%rip), %xmm10
    addsd %xmm10, %xmm9
    mulsd .Lsixth_c(%rip), %xmm9
    movsd %xmm12, %xmm10
    mulsd .Ld2m(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm15

    movsd %xmm2, %xmm9
    mulsd .Ltwo_c(%rip), %xmm9
    movsd %xmm3, %xmm10
    mulsd .Lfive_c(%rip), %xmm10
    addsd %xmm10, %xmm9
    subsd %xmm8, %xmm9
    mulsd .Lsixth_c(%rip), %xmm9
    movsd %xmm13, %xmm10
    mulsd .Ld3r(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm15

    divsd %xmm14, %xmm15
    movsd %xmm15, -768(%rbx)

    # left branch
    movsd %xmm11, %xmm9
    mulsd .Ld1l(%rip), %xmm9
    movsd %xmm9, %xmm14
    movsd %xmm12, %xmm9
    mulsd .Ld2m(%rip), %xmm9
    addsd %xmm9, %xmm14
    movsd %xmm13, %xmm9
    mulsd .Ld3l(%rip), %xmm9
    addsd %xmm9, %xmm14

    xorpd %xmm15, %xmm15

    xorpd %xmm9, %xmm9
    subsd %xmm0, %xmm9
    movsd %xmm1, %xmm10
    mulsd .Lfive_c(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm2, %xmm10
    mulsd .Ltwo_c(%rip), %xmm10
    addsd %xmm10, %xmm9
    mulsd .Lsixth_c(%rip), %xmm9
    movsd %xmm11, %xmm10
    mulsd .Ld1l(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm15

    movsd %xmm1, %xmm9
    mulsd .Ltwo_c(%rip), %xmm9
    movsd %xmm2, %xmm10
    mulsd .Lfive_c(%rip), %xmm10
    addsd %xmm10, %xmm9
    subsd %xmm3, %xmm9
    mulsd .Lsixth_c(%rip), %xmm9
    movsd %xmm12, %xmm10
    mulsd .Ld2m(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm15

    movsd %xmm2, %xmm9
    mulsd .Leleven_c(%rip), %xmm9
    movsd %xmm3, %xmm10
    mulsd .Lseven_c(%rip), %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm8, %xmm10
    mulsd .Ltwo_c(%rip), %xmm10
    addsd %xmm10, %xmm9
    mulsd .Lsixth_c(%rip), %xmm9
    movsd %xmm13, %xmm10
    mulsd .Ld3l(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm15

    divsd %xmm14, %xmm15
    movsd %xmm15, -760(%rbx)

    # blend
    lea 1(%rcx), %rdx
    movsd (%rbx,%rdx,8), %xmm9
    movsd -768(%rbx), %xmm10
    movsd -760(%rbx), %xmm11

    movsd %xmm10, %xmm12
    subsd %xmm2, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm2, %xmm13
    addsd %xmm12, %xmm13

    movsd %xmm11, %xmm12
    subsd %xmm2, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm2, %xmm14
    addsd %xmm12, %xmm14

    movsd %xmm13, %xmm10
    subsd %xmm2, %xmm10
    movsd %xmm2, %xmm11
    subsd %xmm14, %xmm11
    mulsd %xmm11, %xmm10
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm10
    jbe .Lseteq
    jmp .Lstorerl
.Lseteq:
    movsd %xmm2, %xmm13
    movsd %xmm2, %xmm14
.Lstorerl:
    lea 1(%rcx), %rdx
    imul $56, %rdx
    lea (%rdx,%r9,8), %rdx

    movsd %xmm13, (%rbp,%rdx,1)
    movsd %xmm14, (%r15,%rdx,1)

    inc %r9
    jmp .Lk_loop
.Lk_done:

    lea 1(%rcx), %rdx
    imul $56, %rdx

    movsd (%rbp,%rdx,1), %xmm0
    maxsd %xmm5, %xmm0
    movsd %xmm0, (%rbp,%rdx,1)

    movsd 32(%rbp,%rdx,1), %xmm0
    maxsd %xmm6, %xmm0
    movsd %xmm0, 32(%rbp,%rdx,1)

    movsd (%r15,%rdx,1), %xmm0
    maxsd %xmm5, %xmm0
    movsd %xmm0, (%r15,%rdx,1)

    movsd 32(%r15,%rdx,1), %xmm0
    maxsd %xmm6, %xmm0
    movsd %xmm0, 32(%r15,%rdx,1)

    inc %rcx
    jmp .Lstage2_loop
.Lstage2_done:

    #################### STAGE 3: Riemann flux + viscosity ####################
    mov $0, %r8
.Lface_loop:
    cmp %r12, %r8
    jg .Lface_loop_end

    mov %r8, %rdx
    imul $56, %rdx
    movsd (%rbp,%rdx,1), %xmm0
    movsd %xmm0, -768(%rbx)
    movsd 8(%rbp,%rdx,1), %xmm0
    movsd %xmm0, -760(%rbx)
    movsd 16(%rbp,%rdx,1), %xmm0
    movsd %xmm0, -752(%rbx)
    movsd 24(%rbp,%rdx,1), %xmm0
    movsd %xmm0, -744(%rbx)
    movsd 32(%rbp,%rdx,1), %xmm0
    movsd %xmm0, -736(%rbx)
    movsd 40(%rbp,%rdx,1), %xmm0
    movsd %xmm0, -728(%rbx)
    movsd 48(%rbp,%rdx,1), %xmm0
    movsd %xmm0, -720(%rbx)

    lea 1(%r8), %rcx
    imul $56, %rcx
    movsd (%r15,%rcx,1), %xmm0
    movsd %xmm0, -712(%rbx)
    movsd 8(%r15,%rcx,1), %xmm0
    movsd %xmm0, -704(%rbx)
    movsd 16(%r15,%rcx,1), %xmm0
    movsd %xmm0, -696(%rbx)
    movsd 24(%r15,%rcx,1), %xmm0
    movsd %xmm0, -688(%rbx)
    movsd 32(%r15,%rcx,1), %xmm0
    movsd %xmm0, -680(%rbx)
    movsd 40(%r15,%rcx,1), %xmm0
    movsd %xmm0, -672(%rbx)
    movsd 48(%r15,%rcx,1), %xmm0
    movsd %xmm0, -664(%rbx)

    xorpd %xmm9, %xmm9
    movsd -768(%rbx), %xmm0
    comisd %xmm9, %xmm0
    jbe .Lchk2
    comisd %xmm4, %xmm0
    jae .Lchk2
    jmp .Lzero_flux
.Lchk2:
    movsd -712(%rbx), %xmm0
    comisd %xmm9, %xmm0
    jbe .Lchk3
    comisd %xmm4, %xmm0
    jae .Lchk3
    jmp .Lzero_flux
.Lchk3:
    movsd -736(%rbx), %xmm0
    comisd %xmm9, %xmm0
    jbe .Lchk4
    comisd %xmm4, %xmm0
    jae .Lchk4
    jmp .Lzero_flux
.Lchk4:
    movsd -680(%rbx), %xmm0
    comisd %xmm9, %xmm0
    jbe .Lcompute_main
    comisd %xmm4, %xmm0
    jae .Lcompute_main
    jmp .Lzero_flux

.Lzero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, -288(%rbx)
    movsd %xmm0, -280(%rbx)
    movsd %xmm0, -272(%rbx)
    movsd %xmm0, -264(%rbx)
    movsd %xmm0, -256(%rbx)
    jmp .Lafter_riemann

.Lcompute_main:
    movsd -728(%rbx), %xmm0
    mulsd -736(%rbx), %xmm0
    divsd -768(%rbx), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -656(%rbx)

    movsd -672(%rbx), %xmm0
    mulsd -680(%rbx), %xmm0
    divsd -712(%rbx), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -648(%rbx)

    movsd -760(%rbx), %xmm0
    subsd -656(%rbx), %xmm0
    movsd -704(%rbx), %xmm1
    subsd -648(%rbx), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -640(%rbx)

    movsd -760(%rbx), %xmm0
    addsd -656(%rbx), %xmm0
    movsd -704(%rbx), %xmm1
    addsd -648(%rbx), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -632(%rbx)

    movsd -760(%rbx), %xmm0
    mulsd %xmm0, %xmm0
    movsd -752(%rbx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -744(%rbx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd -768(%rbx), %xmm0
    mulsd .Lhalf_c(%rip), %xmm0
    addsd -720(%rbx), %xmm0
    movsd %xmm0, -624(%rbx)

    movsd -704(%rbx), %xmm0
    mulsd %xmm0, %xmm0
    movsd -696(%rbx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -688(%rbx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd -712(%rbx), %xmm0
    mulsd .Lhalf_c(%rip), %xmm0
    addsd -664(%rbx), %xmm0
    movsd %xmm0, -616(%rbx)

    movsd -768(%rbx), %xmm0
    movsd %xmm0, -608(%rbx)
    movsd -768(%rbx), %xmm0
    mulsd -760(%rbx), %xmm0
    movsd %xmm0, -600(%rbx)
    movsd -768(%rbx), %xmm0
    mulsd -752(%rbx), %xmm0
    movsd %xmm0, -592(%rbx)
    movsd -768(%rbx), %xmm0
    mulsd -744(%rbx), %xmm0
    movsd %xmm0, -584(%rbx)
    movsd -624(%rbx), %xmm0
    movsd %xmm0, -576(%rbx)

    movsd -712(%rbx), %xmm0
    movsd %xmm0, -568(%rbx)
    movsd -712(%rbx), %xmm0
    mulsd -704(%rbx), %xmm0
    movsd %xmm0, -560(%rbx)
    movsd -712(%rbx), %xmm0
    mulsd -696(%rbx), %xmm0
    movsd %xmm0, -552(%rbx)
    movsd -712(%rbx), %xmm0
    mulsd -688(%rbx), %xmm0
    movsd %xmm0, -544(%rbx)
    movsd -616(%rbx), %xmm0
    movsd %xmm0, -536(%rbx)

    movsd -600(%rbx), %xmm0
    movsd %xmm0, -528(%rbx)
    movsd -600(%rbx), %xmm0
    mulsd -760(%rbx), %xmm0
    addsd -736(%rbx), %xmm0
    movsd %xmm0, -520(%rbx)
    movsd -600(%rbx), %xmm0
    mulsd -752(%rbx), %xmm0
    movsd %xmm0, -512(%rbx)
    movsd -600(%rbx), %xmm0
    mulsd -744(%rbx), %xmm0
    movsd %xmm0, -504(%rbx)
    movsd -624(%rbx), %xmm0
    addsd -736(%rbx), %xmm0
    mulsd -760(%rbx), %xmm0
    movsd %xmm0, -496(%rbx)

    movsd -560(%rbx), %xmm0
    movsd %xmm0, -488(%rbx)
    movsd -560(%rbx), %xmm0
    mulsd -704(%rbx), %xmm0
    addsd -680(%rbx), %xmm0
    movsd %xmm0, -480(%rbx)
    movsd -560(%rbx), %xmm0
    mulsd -696(%rbx), %xmm0
    movsd %xmm0, -472(%rbx)
    movsd -560(%rbx), %xmm0
    mulsd -688(%rbx), %xmm0
    movsd %xmm0, -464(%rbx)
    movsd -616(%rbx), %xmm0
    addsd -680(%rbx), %xmm0
    mulsd -704(%rbx), %xmm0
    movsd %xmm0, -456(%rbx)

    mov -8(%rbx), %r9
    test %r9, %r9
    jz .Luse_std

    mov -16(%rbx), %r10
    mov %r8, %rax
    mov (%r10,%rax,8), %rdx
    lea 1(%r8), %rax
    mov (%r10,%rax,8), %rcx
    or %rcx, %rdx
    jz .Luse_std

    movsd -640(%rbx), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Ltake_FL
    movsd -632(%rbx), %xmm0
    comisd %xmm1, %xmm0
    jb .Ltake_FR

    movsd -640(%rbx), %xmm9
    movsd -632(%rbx), %xmm10
    movsd %xmm10, %xmm11
    subsd %xmm9, %xmm11
    movsd %xmm10, %xmm12
    mulsd %xmm9, %xmm12
    xor %rcx, %rcx
.Lhll_loop:
    movsd -528(%rbx,%rcx,8), %xmm0
    mulsd %xmm10, %xmm0
    movsd -488(%rbx,%rcx,8), %xmm1
    mulsd %xmm9, %xmm1
    subsd %xmm1, %xmm0
    movsd -568(%rbx,%rcx,8), %xmm1
    subsd -608(%rbx,%rcx,8), %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm11, %xmm0
    movsd %xmm0, -288(%rbx,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jl .Lhll_loop
    jmp .Lafter_riemann

.Ltake_FL:
    xor %rcx, %rcx
.Lcopy_FL:
    movsd -528(%rbx,%rcx,8), %xmm0
    movsd %xmm0, -288(%rbx,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jl .Lcopy_FL
    jmp .Lafter_riemann

.Ltake_FR:
    xor %rcx, %rcx
.Lcopy_FR:
    movsd -488(%rbx,%rcx,8), %xmm0
    movsd %xmm0, -288(%rbx,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jl .Lcopy_FR
    jmp .Lafter_riemann

.Luse_std:
    movsd -640(%rbx), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Ltake_FL2

    movsd -632(%rbx), %xmm0
    subsd -704(%rbx), %xmm0
    movsd -712(%rbx), %xmm1
    mulsd -704(%rbx), %xmm1
    mulsd %xmm0, %xmm1

    movsd -640(%rbx), %xmm2
    subsd -760(%rbx), %xmm2
    movsd -768(%rbx), %xmm3
    mulsd -760(%rbx), %xmm3
    mulsd %xmm2, %xmm3

    subsd %xmm3, %xmm1
    addsd -736(%rbx), %xmm1
    subsd -680(%rbx), %xmm1

    movsd -712(%rbx), %xmm8
    mulsd %xmm0, %xmm8
    movsd -768(%rbx), %xmm9
    mulsd %xmm2, %xmm9
    subsd %xmm9, %xmm8

    divsd %xmm8, %xmm1
    movsd %xmm1, -448(%rbx)

    movsd -768(%rbx), %xmm2
    movsd -640(%rbx), %xmm3
    subsd -760(%rbx), %xmm3
    mulsd %xmm3, %xmm2
    movsd -448(%rbx), %xmm0
    subsd -760(%rbx), %xmm0
    mulsd %xmm0, %xmm2
    addsd -736(%rbx), %xmm2
    movsd %xmm2, -440(%rbx)

    xorpd %xmm9, %xmm9
    movsd -448(%rbx), %xmm0
    comisd %xmm9, %xmm0
    jae .Lpick_L
    movsd -632(%rbx), %xmm0
    comisd %xmm9, %xmm0
    jae .Lpick_R

    xor %rcx, %rcx
.Lcopy_FR2:
    movsd -488(%rbx,%rcx,8), %xmm0
    movsd %xmm0, -288(%rbx,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jl .Lcopy_FR2
    jmp .Lafter_riemann

.Lpick_L:
    movsd -768(%rbx), %xmm0
    movsd %xmm0, -376(%rbx)
    movsd -760(%rbx), %xmm0
    movsd %xmm0, -368(%rbx)
    movsd -752(%rbx), %xmm0
    movsd %xmm0, -360(%rbx)
    movsd -744(%rbx), %xmm0
    movsd %xmm0, -352(%rbx)
    movsd -736(%rbx), %xmm0
    movsd %xmm0, -344(%rbx)
    movsd -624(%rbx), %xmm0
    movsd %xmm0, -336(%rbx)
    movsd -640(%rbx), %xmm0
    movsd %xmm0, -432(%rbx)
    mov $0, %r9
    jmp .Ldo_star

.Lpick_R:
    movsd -712(%rbx), %xmm0
    movsd %xmm0, -376(%rbx)
    movsd -704(%rbx), %xmm0
    movsd %xmm0, -368(%rbx)
    movsd -696(%rbx), %xmm0
    movsd %xmm0, -360(%rbx)
    movsd -688(%rbx), %xmm0
    movsd %xmm0, -352(%rbx)
    movsd -680(%rbx), %xmm0
    movsd %xmm0, -344(%rbx)
    movsd -616(%rbx), %xmm0
    movsd %xmm0, -336(%rbx)
    movsd -632(%rbx), %xmm0
    movsd %xmm0, -432(%rbx)
    mov $40, %r9
    jmp .Ldo_star

.Ldo_star:
    movsd -432(%rbx), %xmm0
    movsd -448(%rbx), %xmm1
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, -424(%rbx)

    movsd %xmm0, %xmm3
    subsd -368(%rbx), %xmm3
    movsd %xmm3, %xmm8
    divsd %xmm2, %xmm8

    movsd -376(%rbx), %xmm9
    mulsd %xmm8, %xmm9
    movsd %xmm9, -416(%rbx)

    movsd %xmm9, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, -408(%rbx)

    movsd -376(%rbx), %xmm10
    mulsd -360(%rbx), %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm10, -400(%rbx)

    movsd -376(%rbx), %xmm10
    mulsd -352(%rbx), %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm10, -392(%rbx)

    movsd -336(%rbx), %xmm10
    mulsd %xmm8, %xmm10
    movsd -440(%rbx), %xmm11
    mulsd %xmm1, %xmm11
    movsd -344(%rbx), %xmm12
    mulsd -368(%rbx), %xmm12
    subsd %xmm12, %xmm11
    divsd %xmm2, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, -384(%rbx)

    lea -608(%rbx,%r9,1), %r10
    lea -528(%rbx,%r9,1), %r11
    xor %rcx, %rcx
.Lstarloop:
    movsd (%r10,%rcx,8), %xmm0
    movsd -416(%rbx,%rcx,8), %xmm1
    subsd %xmm0, %xmm1
    movsd -432(%rbx), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%r11,%rcx,8), %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, -288(%rbx,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jl .Lstarloop
    jmp .Lafter_riemann

.Ltake_FL2:
    xor %rcx, %rcx
.Lcopy_FL2:
    movsd -528(%rbx,%rcx,8), %xmm0
    movsd %xmm0, -288(%rbx,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jl .Lcopy_FL2

.Lafter_riemann:
    lea 3(%r8), %rax
    imul $56, %rax
    add %r13, %rax
    lea 4(%r8), %rdx
    imul $56, %rdx
    add %r13, %rdx

    movsd 8(%rdx), %xmm0
    movsd 8(%rax), %xmm1
    subsd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    mulsd %xmm7, %xmm1

    movsd (%rax), %xmm3
    movsd 8(%rax), %xmm8
    movsd 16(%rax), %xmm9
    movsd 24(%rax), %xmm10
    movsd 48(%rax), %xmm11

    movsd %xmm8, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm9, %xmm13
    mulsd %xmm9, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm10, %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm3, %xmm12
    mulsd .Lhalf_c(%rip), %xmm12
    addsd %xmm11, %xmm12

    movsd %xmm3, -608(%rbx)
    movsd %xmm3, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -600(%rbx)
    movsd %xmm3, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, -592(%rbx)
    movsd %xmm3, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -584(%rbx)
    movsd %xmm12, -576(%rbx)

    movsd (%rdx), %xmm3
    movsd 8(%rdx), %xmm8
    movsd 16(%rdx), %xmm9
    movsd 24(%rdx), %xmm10
    movsd 48(%rdx), %xmm11

    movsd %xmm8, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm9, %xmm13
    mulsd %xmm9, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm10, %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm3, %xmm12
    mulsd .Lhalf_c(%rip), %xmm12
    addsd %xmm11, %xmm12

    movsd %xmm3, -568(%rbx)
    movsd %xmm3, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -560(%rbx)
    movsd %xmm3, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, -552(%rbx)
    movsd %xmm3, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -544(%rbx)
    movsd %xmm12, -536(%rbx)

    xor %rcx, %rcx
.Lvisc_loop:
    movsd -608(%rbx,%rcx,8), %xmm0
    movsd -568(%rbx,%rcx,8), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd -288(%rbx,%rcx,8), %xmm2
    addsd %xmm2, %xmm0
    mov %r8, %rax
    imul $5, %rax
    add %rcx, %rax
    movsd %xmm0, (%r14,%rax,8)
    inc %rcx
    cmp $5, %rcx
    jl .Lvisc_loop

    inc %r8
    jmp .Lface_loop
.Lface_loop_end:

    mov -24(%rbx), %rax
    lea -768(%rbx,%rax,1), %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size spark_faceflux, .-spark_faceflux
