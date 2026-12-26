# spark_faceflux - x86-64 SysV AT&T GAS implementation
# No external calls; only internal subroutines (flattening, reconstruct, riemann).

        .macro QLOAD xmmdst, qbase, idxreg, delta, v, scratch
        lea     \delta+4(\idxreg), \scratch
        imul    $56, \scratch
        add     \qbase, \scratch
        movsd   \v*8(\scratch), \xmmdst
        .endm

        .macro QBASE dst, qbase, idxreg, delta
        lea     \delta+4(\idxreg), \dst
        imul    $56, \dst
        add     \qbase, \dst
        .endm

        .section .rodata
        .align 16
ABS_MASK:
        .quad   0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
        .align 8
C_ONE:    .double 1.0
C_HALF:   .double 0.5
C_TWO:    .double 2.0
C_THREE:  .double 3.0
C_FOUR:   .double 4.0
C_085:    .double 0.85
C_075:    .double 0.75
C_025:    .double 0.25
C_1EM99:  .double 1e-99
C_1EM36:  .double 1e-36
C_01:     .double 0.1
C_06:     .double 0.6
C_03:     .double 0.3
C_1312:   .double 1.08333333333333333333
C_2_6:    .double 0.33333333333333333333
C_7_6:    .double 1.16666666666666666667
C_11_6:   .double 1.83333333333333333333
C_1_6:    .double 0.16666666666666666667
C_5_6:    .double 0.83333333333333333333

        .text
        .globl spark_faceflux
        .equ OFF_N, -8
        .equ OFF_Q, -16
        .equ OFF_SHOCK, -24
        .equ OFF_HYBRID, -32
        .equ OFF_TINY, -40
        .equ OFF_SMALLDENS, -48
        .equ OFF_SMALLPRES, -56
        .equ OFF_CVISC, -64
        .equ OFF_FLUX, -72
        .equ OFF_C, -80
        .equ OFF_PREVP, -136
        .equ OFF_QM, -192
        .equ OFF_QP, -248

spark_faceflux:
        push    %rbp
        mov     %rsp, %rbp
        sub     $256, %rsp

        mov     %rdi, OFF_N(%rbp)
        mov     %rsi, OFF_Q(%rbp)
        mov     %rdx, OFF_SHOCK(%rbp)
        mov     %rcx, OFF_HYBRID(%rbp)
        movsd   %xmm0, OFF_TINY(%rbp)
        movsd   %xmm1, OFF_SMALLDENS(%rbp)
        movsd   %xmm2, OFF_SMALLPRES(%rbp)
        movsd   %xmm3, OFF_CVISC(%rbp)
        mov     %r8, OFF_FLUX(%rbp)

        mov     $-1, %rax
        mov     %rax, OFF_C(%rbp)

.Lmain_loop:
        mov     OFF_C(%rbp), %rax
        mov     OFF_N(%rbp), %rcx
        cmp     %rcx, %rax
        jg      .Lmain_done

        mov     OFF_Q(%rbp), %rdi
        mov     OFF_C(%rbp), %rsi
        call    flattening

        mov     OFF_Q(%rbp), %rdi
        mov     OFF_C(%rbp), %rsi
        movsd   OFF_SMALLDENS(%rbp), %xmm1
        movsd   OFF_SMALLPRES(%rbp), %xmm2
        lea     OFF_QM(%rbp), %rdx
        lea     OFF_QP(%rbp), %rcx
        call    reconstruct

        mov     OFF_C(%rbp), %rax
        cmp     $0, %rax
        jl      .Lmain_skip_flux

        mov     OFF_HYBRID(%rbp), %rax
        test    %rax, %rax
        jz      .Lhll_flag_zero
        mov     OFF_SHOCK(%rbp), %rcx
        mov     OFF_C(%rbp), %rdx
        mov     (%rcx,%rdx,8), %r8
        mov     8(%rcx,%rdx,8), %r9
        or      %r9, %r8
        test    %r8, %r8
        jz      .Lhll_flag_zero
        mov     $1, %rax
        jmp     .Lhll_flag_done
.Lhll_flag_zero:
        xor     %rax, %rax
.Lhll_flag_done:
        mov     %rax, %r9

        lea     OFF_PREVP(%rbp), %rdi
        lea     OFF_QM(%rbp), %rsi
        mov     %r9, %rdx
        movsd   OFF_TINY(%rbp), %xmm0
        mov     OFF_FLUX(%rbp), %rcx
        mov     OFF_C(%rbp), %rax
        imul    $40, %rax
        add     %rax, %rcx
        call    riemann

        mov     OFF_FLUX(%rbp), %rcx
        mov     OFF_C(%rbp), %rax
        imul    $40, %rax
        add     %rax, %rcx

        mov     OFF_Q(%rbp), %rdi
        mov     OFF_C(%rbp), %rsi
        QBASE   %r10, %rdi, %rsi, -1
        QBASE   %r11, %rdi, %rsi, 0

        movsd   8(%r10), %xmm0
        subsd   8(%r11), %xmm0
        pxor    %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        movsd   OFF_CVISC(%rbp), %xmm2
        mulsd   %xmm2, %xmm0            # avisc

        movsd   8(%r10), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   16(%r10), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   24(%r10), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        mulsd   C_HALF(%rip), %xmm3
        mulsd   0(%r10), %xmm3
        addsd   48(%r10), %xmm3         # ea

        movsd   8(%r11), %xmm5
        mulsd   %xmm5, %xmm5
        movsd   16(%r11), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        movsd   24(%r11), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   C_HALF(%rip), %xmm5
        mulsd   0(%r11), %xmm5
        addsd   48(%r11), %xmm5         # eb

        movsd   0(%r10), %xmm6
        subsd   0(%r11), %xmm6
        mulsd   %xmm0, %xmm6
        movsd   0(%rcx), %xmm7
        addsd   %xmm6, %xmm7
        movsd   %xmm7, 0(%rcx)

        movsd   0(%r10), %xmm6
        mulsd   8(%r10), %xmm6
        movsd   0(%r11), %xmm7
        mulsd   8(%r11), %xmm7
        subsd   %xmm7, %xmm6
        mulsd   %xmm0, %xmm6
        movsd   8(%rcx), %xmm7
        addsd   %xmm6, %xmm7
        movsd   %xmm7, 8(%rcx)

        movsd   0(%r10), %xmm6
        mulsd   16(%r10), %xmm6
        movsd   0(%r11), %xmm7
        mulsd   16(%r11), %xmm7
        subsd   %xmm7, %xmm6
        mulsd   %xmm0, %xmm6
        movsd   16(%rcx), %xmm7
        addsd   %xmm6, %xmm7
        movsd   %xmm7, 16(%rcx)

        movsd   0(%r10), %xmm6
        mulsd   24(%r10), %xmm6
        movsd   0(%r11), %xmm7
        mulsd   24(%r11), %xmm7
        subsd   %xmm7, %xmm6
        mulsd   %xmm0, %xmm6
        movsd   24(%rcx), %xmm7
        addsd   %xmm6, %xmm7
        movsd   %xmm7, 24(%rcx)

        movapd  %xmm3, %xmm6
        subsd   %xmm5, %xmm6
        mulsd   %xmm0, %xmm6
        movsd   32(%rcx), %xmm7
        addsd   %xmm6, %xmm7
        movsd   %xmm7, 32(%rcx)

.Lmain_skip_flux:
        .irp i,0,1,2,3,4,5,6
        movsd   OFF_QP+8*\i(%rbp), %xmm0
        movsd   %xmm0, OFF_PREVP+8*\i(%rbp)
        .endr

        mov     OFF_C(%rbp), %rax
        inc     %rax
        mov     %rax, OFF_C(%rbp)
        jmp     .Lmain_loop

.Lmain_done:
        leave
        ret

#===========================================================================
flattening:
        # rdi = q, rsi = i   -> returns xmm0 = f
        lea     -1(%rsi), %r10
        movsd   C_ONE(%rip), %xmm0
        xor     %r9d, %r9d
.Lflat_loop:
        QLOAD   %xmm1, %rdi, %r10, 1, 4, %r11
        QLOAD   %xmm2, %rdi, %r10, -1, 4, %r11
        movapd  %xmm1, %xmm3
        subsd   %xmm2, %xmm3            # dp

        QLOAD   %xmm1, %rdi, %r10, 2, 4, %r11
        QLOAD   %xmm2, %rdi, %r10, -2, 4, %r11
        movapd  %xmm1, %xmm4
        subsd   %xmm2, %xmm4             # dp2

        movapd  %xmm3, %xmm5
        andpd   ABS_MASK(%rip), %xmm5     # ad
        movapd  %xmm4, %xmm6
        andpd   ABS_MASK(%rip), %xmm6      # ad2

        movsd   C_1EM99(%rip), %xmm7
        maxsd   %xmm7, %xmm6                # ad2 clamped

        movapd  %xmm5, %xmm8
        divsd   %xmm6, %xmm8                  # beta

        QLOAD   %xmm9, %rdi, %r10, 0, 5, %r11   # gamc
        QLOAD   %xmm10, %rdi, %r10, 0, 4, %r11  # pres
        mulsd   %xmm10, %xmm9                     # gamc*pres
        movapd  %xmm5, %xmm11
        divsd   %xmm9, %xmm11                       # z

        movsd   C_085(%rip), %xmm12
        movapd  %xmm12, %xmm13
        subsd   %xmm8, %xmm13                         # 0.85-beta
        movsd   C_085(%rip), %xmm14
        subsd   C_075(%rip), %xmm14                    # 0.85-0.75
        divsd   %xmm14, %xmm13                           # f
        movsd   C_ONE(%rip), %xmm9
        minsd   %xmm9, %xmm13
        pxor    %xmm9, %xmm9
        maxsd   %xmm9, %xmm13

        QLOAD   %xmm1, %rdi, %r10, 1, 1, %r11     # ii+1 velx
        QLOAD   %xmm2, %rdi, %r10, -1, 1, %r11    # ii-1 velx
        comisd  %xmm2, %xmm1
        jb      .Lflat_lt
        movsd   C_ONE(%rip), %xmm13
        jmp     .Lflat_endif
.Lflat_lt:
        movsd   C_075(%rip), %xmm3
        movapd  %xmm3, %xmm4
        subsd   %xmm11, %xmm4
        movsd   C_075(%rip), %xmm5
        subsd   C_025(%rip), %xmm5
        divsd   %xmm5, %xmm4
        movsd   C_ONE(%rip), %xmm6
        minsd   %xmm6, %xmm4
        maxsd   %xmm4, %xmm13
.Lflat_endif:
        minsd   %xmm13, %xmm0
        inc     %r10
        inc     %r9d
        cmp     $3, %r9d
        jl      .Lflat_loop
        ret

#===========================================================================
reconstruct:
        # rdi=q, rsi=i, xmm0=f, xmm1=smalldens, xmm2=smallpres, rdx=qm, rcx=qp
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $32, %rsp
        movsd   %xmm0, -72(%rbp)
        movsd   %xmm1, -64(%rbp)
        movsd   %xmm2, -56(%rbp)

        QBASE   %rbx, %rdi, %rsi, -2
        QBASE   %r12, %rdi, %rsi, -1
        QBASE   %r13, %rdi, %rsi, 0
        QBASE   %r14, %rdi, %rsi, 1
        QBASE   %r15, %rdi, %rsi, 2

        xor     %r8, %r8
.Lrec_loop:
        movsd   (%rbx,%r8,8), %xmm0
        movsd   (%r12,%r8,8), %xmm1
        movsd   (%r13,%r8,8), %xmm2
        movsd   (%r14,%r8,8), %xmm3
        movsd   (%r15,%r8,8), %xmm4

        # b1
        movapd  %xmm0, %xmm5
        movapd  %xmm1, %xmm9
        mulsd   C_TWO(%rip), %xmm9
        subsd   %xmm9, %xmm5
        addsd   %xmm2, %xmm5

        movapd  %xmm1, %xmm9
        mulsd   C_FOUR(%rip), %xmm9
        movapd  %xmm0, %xmm10
        subsd   %xmm9, %xmm10
        movapd  %xmm2, %xmm9
        mulsd   C_THREE(%rip), %xmm9
        addsd   %xmm9, %xmm10

        mulsd   %xmm5, %xmm5
        mulsd   C_1312(%rip), %xmm5
        mulsd   %xmm10, %xmm10
        mulsd   C_025(%rip), %xmm10
        addsd   %xmm10, %xmm5

        # b2
        movapd  %xmm1, %xmm6
        movapd  %xmm2, %xmm9
        mulsd   C_TWO(%rip), %xmm9
        subsd   %xmm9, %xmm6
        addsd   %xmm3, %xmm6

        movapd  %xmm1, %xmm9
        subsd   %xmm3, %xmm9

        mulsd   %xmm6, %xmm6
        mulsd   C_1312(%rip), %xmm6
        mulsd   %xmm9, %xmm9
        mulsd   C_025(%rip), %xmm9
        addsd   %xmm9, %xmm6

        # b3
        movapd  %xmm2, %xmm7
        movapd  %xmm3, %xmm9
        mulsd   C_TWO(%rip), %xmm9
        subsd   %xmm9, %xmm7
        addsd   %xmm4, %xmm7

        movapd  %xmm2, %xmm9
        mulsd   C_THREE(%rip), %xmm9
        movapd  %xmm3, %xmm10
        mulsd   C_FOUR(%rip), %xmm10
        subsd   %xmm10, %xmm9
        addsd   %xmm4, %xmm9

        mulsd   %xmm7, %xmm7
        mulsd   C_1312(%rip), %xmm7
        mulsd   %xmm9, %xmm9
        mulsd   C_025(%rip), %xmm9
        addsd   %xmm9, %xmm7

        # tau
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   ABS_MASK(%rip), %xmm8

        movapd  %xmm5, %xmm9
        addsd   C_1EM36(%rip), %xmm9
        movapd  %xmm8, %xmm10
        divsd   %xmm9, %xmm10
        addsd   C_ONE(%rip), %xmm10
        movapd  %xmm10, %xmm5

        movapd  %xmm6, %xmm9
        addsd   C_1EM36(%rip), %xmm9
        movapd  %xmm8, %xmm10
        divsd   %xmm9, %xmm10
        addsd   C_ONE(%rip), %xmm10
        movapd  %xmm10, %xmm6

        movapd  %xmm7, %xmm9
        addsd   C_1EM36(%rip), %xmm9
        movapd  %xmm8, %xmm10
        divsd   %xmm9, %xmm10
        addsd   C_ONE(%rip), %xmm10
        movapd  %xmm10, %xmm7

        # up
        movapd  %xmm5, %xmm9
        mulsd   C_01(%rip), %xmm9
        movapd  %xmm6, %xmm10
        mulsd   C_06(%rip), %xmm10
        movapd  %xmm7, %xmm11
        mulsd   C_03(%rip), %xmm11
        movapd  %xmm9, %xmm12
        addsd   %xmm10, %xmm12
        addsd   %xmm11, %xmm12
        movsd   C_ONE(%rip), %xmm13
        divsd   %xmm12, %xmm13

        movapd  %xmm0, %xmm14
        mulsd   C_2_6(%rip), %xmm14
        movapd  %xmm1, %xmm15
        mulsd   C_7_6(%rip), %xmm15
        subsd   %xmm15, %xmm14
        movapd  %xmm2, %xmm15
        mulsd   C_11_6(%rip), %xmm15
        addsd   %xmm15, %xmm14
        mulsd   %xmm9, %xmm14
        mulsd   %xmm13, %xmm14

        movapd  %xmm1, %xmm9
        mulsd   C_1_6(%rip), %xmm9
        movapd  %xmm2, %xmm8
        mulsd   C_5_6(%rip), %xmm8
        subsd   %xmm9, %xmm8
        movapd  %xmm3, %xmm9
        mulsd   C_2_6(%rip), %xmm9
        addsd   %xmm9, %xmm8
        mulsd   %xmm10, %xmm8
        mulsd   %xmm13, %xmm8
        addsd   %xmm8, %xmm14

        movapd  %xmm2, %xmm9
        mulsd   C_2_6(%rip), %xmm9
        movapd  %xmm3, %xmm8
        mulsd   C_5_6(%rip), %xmm8
        addsd   %xmm8, %xmm9
        movapd  %xmm4, %xmm8
        mulsd   C_1_6(%rip), %xmm8
        subsd   %xmm8, %xmm9
        mulsd   %xmm11, %xmm9
        mulsd   %xmm13, %xmm9
        addsd   %xmm9, %xmm14

        movsd   -72(%rbp), %xmm12
        movapd  %xmm14, %xmm15
        mulsd   %xmm12, %xmm15
        movsd   C_ONE(%rip), %xmm8
        subsd   %xmm12, %xmm8
        movapd  %xmm2, %xmm9
        mulsd   %xmm8, %xmm9
        addsd   %xmm9, %xmm15            # up final

        # um
        movapd  %xmm5, %xmm9
        mulsd   C_03(%rip), %xmm9
        movapd  %xmm6, %xmm10
        mulsd   C_06(%rip), %xmm10
        movapd  %xmm7, %xmm11
        mulsd   C_01(%rip), %xmm11
        movapd  %xmm9, %xmm12
        addsd   %xmm10, %xmm12
        addsd   %xmm11, %xmm12
        movsd   C_ONE(%rip), %xmm13
        divsd   %xmm12, %xmm13

        movapd  %xmm0, %xmm8
        mulsd   C_1_6(%rip), %xmm8
        movapd  %xmm1, %xmm14
        mulsd   C_5_6(%rip), %xmm14
        subsd   %xmm8, %xmm14
        movapd  %xmm2, %xmm8
        mulsd   C_2_6(%rip), %xmm8
        addsd   %xmm8, %xmm14
        mulsd   %xmm9, %xmm14
        mulsd   %xmm13, %xmm14

        movapd  %xmm1, %xmm9
        mulsd   C_2_6(%rip), %xmm9
        movapd  %xmm2, %xmm8
        mulsd   C_5_6(%rip), %xmm8
        addsd   %xmm8, %xmm9
        movapd  %xmm3, %xmm8
        mulsd   C_1_6(%rip), %xmm8
        subsd   %xmm8, %xmm9
        mulsd   %xmm10, %xmm9
        mulsd   %xmm13, %xmm9
        addsd   %xmm9, %xmm14

        movapd  %xmm2, %xmm9
        mulsd   C_11_6(%rip), %xmm9
        movapd  %xmm3, %xmm8
        mulsd   C_7_6(%rip), %xmm8
        subsd   %xmm8, %xmm9
        movapd  %xmm4, %xmm8
        mulsd   C_2_6(%rip), %xmm8
        addsd   %xmm8, %xmm9
        mulsd   %xmm11, %xmm9
        mulsd   %xmm13, %xmm9
        addsd   %xmm9, %xmm14

        movsd   -72(%rbp), %xmm12
        movapd  %xmm14, %xmm8
        mulsd   %xmm12, %xmm8
        movsd   C_ONE(%rip), %xmm9
        subsd   %xmm12, %xmm9
        movapd  %xmm2, %xmm10
        mulsd   %xmm9, %xmm10
        addsd   %xmm10, %xmm8             # um final

        movapd  %xmm15, %xmm9
        subsd   %xmm2, %xmm9
        movapd  %xmm2, %xmm10
        subsd   %xmm8, %xmm10
        mulsd   %xmm10, %xmm9
        pxor    %xmm11, %xmm11
        comisd  %xmm11, %xmm9
        jbe     .Lrec_clamp
        jmp     .Lrec_store
.Lrec_clamp:
        movapd  %xmm2, %xmm15
        movapd  %xmm2, %xmm8
.Lrec_store:
        movsd   %xmm15, (%rcx,%r8,8)
        movsd   %xmm8, (%rdx,%r8,8)

        inc     %r8
        cmp     $7, %r8
        jl      .Lrec_loop

        movsd   (%rcx), %xmm0
        movsd   -64(%rbp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, (%rcx)
        movsd   32(%rcx), %xmm0
        movsd   -56(%rbp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 32(%rcx)
        movsd   (%rdx), %xmm0
        movsd   -64(%rbp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, (%rdx)
        movsd   32(%rdx), %xmm0
        movsd   -56(%rbp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 32(%rdx)

        add     $32, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        leave
        ret

#===========================================================================
riemann:
        # rdi=L, rsi=R, rdx=hll, xmm0=tiny, rcx=F
        push    %rbp
        mov     %rsp, %rbp
        sub     $320, %rsp

        movsd   %xmm0, -248(%rbp)        # tiny

        movsd   0(%rdi), %xmm0
        movsd   %xmm0, -8(%rbp)
        movsd   8(%rdi), %xmm0
        movsd   %xmm0, -16(%rbp)
        movsd   16(%rdi), %xmm0
        movsd   %xmm0, -24(%rbp)
        movsd   24(%rdi), %xmm0
        movsd   %xmm0, -32(%rbp)
        movsd   32(%rdi), %xmm0
        movsd   %xmm0, -40(%rbp)
        movsd   40(%rdi), %xmm0
        movsd   %xmm0, -48(%rbp)
        movsd   48(%rdi), %xmm0
        movsd   %xmm0, -56(%rbp)

        movsd   0(%rsi), %xmm0
        movsd   %xmm0, -64(%rbp)
        movsd   8(%rsi), %xmm0
        movsd   %xmm0, -72(%rbp)
        movsd   16(%rsi), %xmm0
        movsd   %xmm0, -80(%rbp)
        movsd   24(%rsi), %xmm0
        movsd   %xmm0, -88(%rbp)
        movsd   32(%rsi), %xmm0
        movsd   %xmm0, -96(%rbp)
        movsd   40(%rsi), %xmm0
        movsd   %xmm0, -104(%rbp)
        movsd   48(%rsi), %xmm0
        movsd   %xmm0, -112(%rbp)

        xor     %eax, %eax

        movsd   -8(%rbp), %xmm0
        movsd   -248(%rbp), %xmm1
        comisd  %xmm1, %xmm0
        jae     .Lchk1_no
        pxor    %xmm2, %xmm2
        comisd  %xmm2, %xmm0
        jbe     .Lchk1_no
        mov     $1, %eax
.Lchk1_no:
        test    %eax, %eax
        jnz     .Lsmall_zero

        movsd   -64(%rbp), %xmm0
        movsd   -248(%rbp), %xmm1
        comisd  %xmm1, %xmm0
        jae     .Lchk2_no
        pxor    %xmm2, %xmm2
        comisd  %xmm2, %xmm0
        jbe     .Lchk2_no
        mov     $1, %eax
.Lchk2_no:
        test    %eax, %eax
        jnz     .Lsmall_zero

        movsd   -40(%rbp), %xmm0
        movsd   -248(%rbp), %xmm1
        comisd  %xmm1, %xmm0
        jae     .Lchk3_no
        pxor    %xmm2, %xmm2
        comisd  %xmm2, %xmm0
        jbe     .Lchk3_no
        mov     $1, %eax
.Lchk3_no:
        test    %eax, %eax
        jnz     .Lsmall_zero

        movsd   -96(%rbp), %xmm0
        movsd   -248(%rbp), %xmm1
        comisd  %xmm1, %xmm0
        jae     .Lchk4_no
        pxor    %xmm2, %xmm2
        comisd  %xmm2, %xmm0
        jbe     .Lchk4_no
        mov     $1, %eax
.Lchk4_no:
        test    %eax, %eax
        jz      .Lcontinue_riemann

.Lsmall_zero:
        pxor    %xmm0, %xmm0
        movsd   %xmm0, 0(%rcx)
        movsd   %xmm0, 8(%rcx)
        movsd   %xmm0, 16(%rcx)
        movsd   %xmm0, 24(%rcx)
        movsd   %xmm0, 32(%rcx)
        jmp     .Lriemann_ret

.Lcontinue_riemann:
        movsd   -48(%rbp), %xmm0
        mulsd   -40(%rbp), %xmm0
        divsd   -8(%rbp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, -120(%rbp)

        movsd   -104(%rbp), %xmm0
        mulsd   -96(%rbp), %xmm0
        divsd   -64(%rbp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, -128(%rbp)

        movsd   -16(%rbp), %xmm0
        subsd   -120(%rbp), %xmm0
        movsd   -72(%rbp), %xmm1
        subsd   -128(%rbp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, -136(%rbp)

        movsd   -16(%rbp), %xmm0
        addsd   -120(%rbp), %xmm0
        movsd   -72(%rbp), %xmm1
        addsd   -128(%rbp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, -144(%rbp)

        movsd   -16(%rbp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   -24(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   -32(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, -152(%rbp)

        movsd   -72(%rbp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   -80(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   -88(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, -160(%rbp)

        movsd   -8(%rbp), %xmm0
        mulsd   C_HALF(%rip), %xmm0
        mulsd   -152(%rbp), %xmm0
        addsd   -56(%rbp), %xmm0
        movsd   %xmm0, -168(%rbp)

        movsd   -64(%rbp), %xmm0
        mulsd   C_HALF(%rip), %xmm0
        mulsd   -160(%rbp), %xmm0
        addsd   -112(%rbp), %xmm0
        movsd   %xmm0, -176(%rbp)

        movsd   -8(%rbp), %xmm0
        mulsd   -16(%rbp), %xmm0
        movsd   %xmm0, -184(%rbp)

        movsd   -64(%rbp), %xmm0
        mulsd   -72(%rbp), %xmm0
        movsd   %xmm0, -192(%rbp)

        test    %rdx, %rdx
        jz      .Lhllc_path

        # ---- HLL ----
        movsd   -136(%rbp), %xmm0
        pxor    %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        ja      .Lhll_useL
        movsd   -144(%rbp), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Lhll_useR
        jmp     .Lhll_blend

.Lhll_useL:
        movsd   -184(%rbp), %xmm0
        movsd   %xmm0, 0(%rcx)
        movsd   -184(%rbp), %xmm0
        mulsd   -16(%rbp), %xmm0
        addsd   -40(%rbp), %xmm0
        movsd   %xmm0, 8(%rcx)
        movsd   -184(%rbp), %xmm0
        mulsd   -24(%rbp), %xmm0
        movsd   %xmm0, 16(%rcx)
        movsd   -184(%rbp), %xmm0
        mulsd   -32(%rbp), %xmm0
        movsd   %xmm0, 24(%rcx)
        movsd   -168(%rbp), %xmm0
        addsd   -40(%rbp), %xmm0
        mulsd   -16(%rbp), %xmm0
        movsd   %xmm0, 32(%rcx)
        jmp     .Lriemann_ret

.Lhll_useR:
        movsd   -192(%rbp), %xmm0
        movsd   %xmm0, 0(%rcx)
        movsd   -192(%rbp), %xmm0
        mulsd   -72(%rbp), %xmm0
        addsd   -96(%rbp), %xmm0
        movsd   %xmm0, 8(%rcx)
        movsd   -192(%rbp), %xmm0
        mulsd   -80(%rbp), %xmm0
        movsd   %xmm0, 16(%rcx)
        movsd   -192(%rbp), %xmm0
        mulsd   -88(%rbp), %xmm0
        movsd   %xmm0, 24(%rcx)
        movsd   -176(%rbp), %xmm0
        addsd   -96(%rbp), %xmm0
        mulsd   -72(%rbp), %xmm0
        movsd   %xmm0, 32(%rcx)
        jmp     .Lriemann_ret

.Lhll_blend:
        movsd   -144(%rbp), %xmm0
        movsd   -136(%rbp), %xmm1
        movapd  %xmm0, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, -200(%rbp)
        movapd  %xmm0, %xmm3
        subsd   %xmm1, %xmm3
        movsd   %xmm3, -208(%rbp)

        movsd   -144(%rbp), %xmm0
        mulsd   -184(%rbp), %xmm0
        movsd   -136(%rbp), %xmm1
        mulsd   -192(%rbp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   -64(%rbp), %xmm1
        subsd   -8(%rbp), %xmm1
        mulsd   -200(%rbp), %xmm1
        addsd   %xmm1, %xmm0
        divsd   -208(%rbp), %xmm0
        movsd   %xmm0, 0(%rcx)

        movsd   -184(%rbp), %xmm0
        mulsd   -16(%rbp), %xmm0
        addsd   -40(%rbp), %xmm0
        movsd   -192(%rbp), %xmm1
        mulsd   -72(%rbp), %xmm1
        addsd   -96(%rbp), %xmm1
        movsd   -144(%rbp), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   -136(%rbp), %xmm3
        mulsd   %xmm1, %xmm3
        subsd   %xmm3, %xmm2
        movsd   -64(%rbp), %xmm4
        mulsd   -72(%rbp), %xmm4
        movsd   -8(%rbp), %xmm5
        mulsd   -16(%rbp), %xmm5
        subsd   %xmm5, %xmm4
        mulsd   -200(%rbp), %xmm4
        addsd   %xmm4, %xmm2
        divsd   -208(%rbp), %xmm2
        movsd   %xmm2, 8(%rcx)

        movsd   -184(%rbp), %xmm0
        mulsd   -24(%rbp), %xmm0
        movsd   -192(%rbp), %xmm1
        mulsd   -80(%rbp), %xmm1
        movsd   -144(%rbp), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   -136(%rbp), %xmm3
        mulsd   %xmm1, %xmm3
        subsd   %xmm3, %xmm2
        movsd   -64(%rbp), %xmm4
        mulsd   -80(%rbp), %xmm4
        movsd   -8(%rbp), %xmm5
        mulsd   -24(%rbp), %xmm5
        subsd   %xmm5, %xmm4
        mulsd   -200(%rbp), %xmm4
        addsd   %xmm4, %xmm2
        divsd   -208(%rbp), %xmm2
        movsd   %xmm2, 16(%rcx)

        movsd   -184(%rbp), %xmm0
        mulsd   -32(%rbp), %xmm0
        movsd   -192(%rbp), %xmm1
        mulsd   -88(%rbp), %xmm1
        movsd   -144(%rbp), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   -136(%rbp), %xmm3
        mulsd   %xmm1, %xmm3
        subsd   %xmm3, %xmm2
        movsd   -64(%rbp), %xmm4
        mulsd   -88(%rbp), %xmm4
        movsd   -8(%rbp), %xmm5
        mulsd   -32(%rbp), %xmm5
        subsd   %xmm5, %xmm4
        mulsd   -200(%rbp), %xmm4
        addsd   %xmm4, %xmm2
        divsd   -208(%rbp), %xmm2
        movsd   %xmm2, 24(%rcx)

        movsd   -168(%rbp), %xmm0
        addsd   -40(%rbp), %xmm0
        mulsd   -16(%rbp), %xmm0
        movsd   -176(%rbp), %xmm1
        addsd   -96(%rbp), %xmm1
        mulsd   -72(%rbp), %xmm1
        movsd   -144(%rbp), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   -136(%rbp), %xmm3
        mulsd   %xmm1, %xmm3
        subsd   %xmm3, %xmm2
        movsd   -176(%rbp), %xmm4
        subsd   -168(%rbp), %xmm4
        mulsd   -200(%rbp), %xmm4
        addsd   %xmm4, %xmm2
        divsd   -208(%rbp), %xmm2
        movsd   %xmm2, 32(%rcx)
        jmp     .Lriemann_ret

.Lhllc_path:
        movsd   -136(%rbp), %xmm0
        pxor    %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        jb      .Lhllc_not_SLge0
        movsd   -184(%rbp), %xmm0
        movsd   %xmm0, 0(%rcx)
        movsd   -184(%rbp), %xmm0
        mulsd   -16(%rbp), %xmm0
        addsd   -40(%rbp), %xmm0
        movsd   %xmm0, 8(%rcx)
        movsd   -184(%rbp), %xmm0
        mulsd   -24(%rbp), %xmm0
        movsd   %xmm0, 16(%rcx)
        movsd   -184(%rbp), %xmm0
        mulsd   -32(%rbp), %xmm0
        movsd   %xmm0, 24(%rcx)
        movsd   -168(%rbp), %xmm0
        addsd   -40(%rbp), %xmm0
        mulsd   -16(%rbp), %xmm0
        movsd   %xmm0, 32(%rcx)
        jmp     .Lriemann_ret

.Lhllc_not_SLge0:
        movsd   -144(%rbp), %xmm0
        subsd   -72(%rbp), %xmm0
        movsd   %xmm0, -224(%rbp)        # nR
        movsd   -136(%rbp), %xmm1
        subsd   -16(%rbp), %xmm1
        movsd   %xmm1, -208(%rbp)        # nL

        movsd   -64(%rbp), %xmm0
        mulsd   -72(%rbp), %xmm0
        mulsd   -224(%rbp), %xmm0
        movsd   -8(%rbp), %xmm1
        mulsd   -16(%rbp), %xmm1
        mulsd   -208(%rbp), %xmm1
        subsd   %xmm1, %xmm0
        addsd   -40(%rbp), %xmm0
        subsd   -96(%rbp), %xmm0

        movsd   -64(%rbp), %xmm1
        mulsd   -224(%rbp), %xmm1
        movsd   -8(%rbp), %xmm2
        mulsd   -208(%rbp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   %xmm1, %xmm0
        movsd   %xmm0, -200(%rbp)         # qs

        movsd   -136(%rbp), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, -216(%rbp)          # dL
        movsd   -144(%rbp), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, -232(%rbp)          # dR

        movsd   -8(%rbp), %xmm1
        mulsd   -208(%rbp), %xmm1
        movsd   -200(%rbp), %xmm2
        subsd   -16(%rbp), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   -40(%rbp), %xmm1
        movsd   %xmm1, -240(%rbp)           # ps

        movsd   -200(%rbp), %xmm0
        pxor    %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        jb      .Lhllc_qsneg

        # ---- left star ----
        movsd   -8(%rbp), %xmm0
        mulsd   -208(%rbp), %xmm0
        divsd   -216(%rbp), %xmm0
        movsd   %xmm0, -272(%rbp)

        movsd   -272(%rbp), %xmm0
        mulsd   -200(%rbp), %xmm0
        movsd   %xmm0, -280(%rbp)

        movsd   -8(%rbp), %xmm0
        mulsd   -24(%rbp), %xmm0
        mulsd   -208(%rbp), %xmm0
        divsd   -216(%rbp), %xmm0
        movsd   %xmm0, -288(%rbp)

        movsd   -8(%rbp), %xmm0
        mulsd   -32(%rbp), %xmm0
        mulsd   -208(%rbp), %xmm0
        divsd   -216(%rbp), %xmm0
        movsd   %xmm0, -296(%rbp)

        movsd   -168(%rbp), %xmm0
        mulsd   -208(%rbp), %xmm0
        divsd   -216(%rbp), %xmm0
        movsd   -240(%rbp), %xmm1
        mulsd   -200(%rbp), %xmm1
        movsd   -40(%rbp), %xmm2
        mulsd   -16(%rbp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   -216(%rbp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, -304(%rbp)

        movsd   -272(%rbp), %xmm0
        subsd   -8(%rbp), %xmm0
        mulsd   -136(%rbp), %xmm0
        addsd   -184(%rbp), %xmm0
        movsd   %xmm0, 0(%rcx)

        movsd   -184(%rbp), %xmm1
        mulsd   -16(%rbp), %xmm1
        addsd   -40(%rbp), %xmm1
        movsd   -280(%rbp), %xmm0
        movsd   -8(%rbp), %xmm2
        mulsd   -16(%rbp), %xmm2
        subsd   %xmm2, %xmm0
        mulsd   -136(%rbp), %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 8(%rcx)

        movsd   -184(%rbp), %xmm1
        mulsd   -24(%rbp), %xmm1
        movsd   -288(%rbp), %xmm0
        movsd   -8(%rbp), %xmm2
        mulsd   -24(%rbp), %xmm2
        subsd   %xmm2, %xmm0
        mulsd   -136(%rbp), %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 16(%rcx)

        movsd   -184(%rbp), %xmm1
        mulsd   -32(%rbp), %xmm1
        movsd   -296(%rbp), %xmm0
        movsd   -8(%rbp), %xmm2
        mulsd   -32(%rbp), %xmm2
        subsd   %xmm2, %xmm0
        mulsd   -136(%rbp), %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 24(%rcx)

        movsd   -168(%rbp), %xmm1
        addsd   -40(%rbp), %xmm1
        mulsd   -16(%rbp), %xmm1
        movsd   -304(%rbp), %xmm0
        subsd   -168(%rbp), %xmm0
        mulsd   -136(%rbp), %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 32(%rcx)
        jmp     .Lriemann_ret

.Lhllc_qsneg:
        movsd   -144(%rbp), %xmm0
        pxor    %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        jb      .Lhllc_useFR

        # ---- right star ----
        movsd   -64(%rbp), %xmm0
        mulsd   -224(%rbp), %xmm0
        divsd   -232(%rbp), %xmm0
        movsd   %xmm0, -272(%rbp)

        movsd   -272(%rbp), %xmm0
        mulsd   -200(%rbp), %xmm0
        movsd   %xmm0, -280(%rbp)

        movsd   -64(%rbp), %xmm0
        mulsd   -80(%rbp), %xmm0
        mulsd   -224(%rbp), %xmm0
        divsd   -232(%rbp), %xmm0
        movsd   %xmm0, -288(%rbp)

        movsd   -64(%rbp), %xmm0
        mulsd   -88(%rbp), %xmm0
        mulsd   -224(%rbp), %xmm0
        divsd   -232(%rbp), %xmm0
        movsd   %xmm0, -296(%rbp)

        movsd   -176(%rbp), %xmm0
        mulsd   -224(%rbp), %xmm0
        divsd   -232(%rbp), %xmm0
        movsd   -240(%rbp), %xmm1
        mulsd   -200(%rbp), %xmm1
        movsd   -96(%rbp), %xmm2
        mulsd   -72(%rbp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   -232(%rbp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, -304(%rbp)

        movsd   -272(%rbp), %xmm0
        subsd   -64(%rbp), %xmm0
        mulsd   -144(%rbp), %xmm0
        addsd   -192(%rbp), %xmm0
        movsd   %xmm0, 0(%rcx)

        movsd   -192(%rbp), %xmm1
        mulsd   -72(%rbp), %xmm1
        addsd   -96(%rbp), %xmm1
        movsd   -280(%rbp), %xmm0
        movsd   -64(%rbp), %xmm2
        mulsd   -72(%rbp), %xmm2
        subsd   %xmm2, %xmm0
        mulsd   -144(%rbp), %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 8(%rcx)

        movsd   -192(%rbp), %xmm1
        mulsd   -80(%rbp), %xmm1
        movsd   -288(%rbp), %xmm0
        movsd   -64(%rbp), %xmm2
        mulsd   -80(%rbp), %xmm2
        subsd   %xmm2, %xmm0
        mulsd   -144(%rbp), %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 16(%rcx)

        movsd   -192(%rbp), %xmm1
        mulsd   -88(%rbp), %xmm1
        movsd   -296(%rbp), %xmm0
        movsd   -64(%rbp), %xmm2
        mulsd   -88(%rbp), %xmm2
        subsd   %xmm2, %xmm0
        mulsd   -144(%rbp), %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 24(%rcx)

        movsd   -176(%rbp), %xmm1
        addsd   -96(%rbp), %xmm1
        mulsd   -72(%rbp), %xmm1
        movsd   -304(%rbp), %xmm0
        subsd   -176(%rbp), %xmm0
        mulsd   -144(%rbp), %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 32(%rcx)
        jmp     .Lriemann_ret

.Lhllc_useFR:
        movsd   -192(%rbp), %xmm0
        movsd   %xmm0, 0(%rcx)
        movsd   -192(%rbp), %xmm0
        mulsd   -72(%rbp), %xmm0
        addsd   -96(%rbp), %xmm0
        movsd   %xmm0, 8(%rcx)
        movsd   -192(%rbp), %xmm0
        mulsd   -80(%rbp), %xmm0
        movsd   %xmm0, 16(%rcx)
        movsd   -192(%rbp), %xmm0
        mulsd   -88(%rbp), %xmm0
        movsd   %xmm0, 24(%rcx)
        movsd   -176(%rbp), %xmm0
        addsd   -96(%rbp), %xmm0
        mulsd   -72(%rbp), %xmm0
        movsd   %xmm0, 32(%rcx)

.Lriemann_ret:
        leave
        ret
