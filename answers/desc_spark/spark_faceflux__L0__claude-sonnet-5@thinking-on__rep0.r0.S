# spark_faceflux - x86-64 SysV AT&T assembly implementation
# No external calls are made; everything is inlined.

    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

#--------------------------------------------------------------
# stack frame offsets (relative to %rsp, frame of size FRAME_SIZE)
#--------------------------------------------------------------
    .equ QM_OFF,        0      # qm[7]
    .equ QP_OFF,        56     # qp[7]
    .equ PP_OFF,        112    # prevp[7]
    .equ TINY_OFF,      168
    .equ SMALLDENS_OFF, 176
    .equ SMALLPRES_OFF, 184
    .equ CVISC_OFF,     192
    .equ FVAL_OFF,      200
    .equ T_OFF,         208
    .equ FRAME_SIZE,    592

spark_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $FRAME_SIZE, %rsp

    mov     %rdi, %r14          # n
    mov     %rsi, %rbx          # q
    mov     %rdx, %r13          # shock
    mov     %rcx, %rbp          # hybrid
    mov     %r8,  %r12          # flux

    movsd   %xmm0, TINY_OFF(%rsp)
    movsd   %xmm1, SMALLDENS_OFF(%rsp)
    movsd   %xmm2, SMALLPRES_OFF(%rsp)
    movsd   %xmm3, CVISC_OFF(%rsp)

    mov     $-1, %r15           # c = -1

.Lloop:
    cmp     %r14, %r15
    jg      .Lloop_end

    #============================================================
    # flattening(q, c)
    #============================================================
    mov     %r15, %rax
    add     $3, %rax
    imul    $56, %rax
    add     %rbx, %rax
    mov     %rax, %r9            # rowbase for ii = c-1

    movsd   L_one(%rip), %xmm0
    movsd   %xmm0, FVAL_OFF(%rsp)   # m = 1.0

    mov     $0, %r10
.Lflat_loop:
    movsd   88(%r9), %xmm0
    movsd   -24(%r9), %xmm1
    subsd   %xmm1, %xmm0           # dp
    movsd   %xmm0, %xmm2
    andpd   abs_mask(%rip), %xmm2  # ad

    movsd   144(%r9), %xmm3
    movsd   -80(%r9), %xmm4
    subsd   %xmm4, %xmm3           # dp2
    andpd   abs_mask(%rip), %xmm3  # ad2
    movsd   L_tiny99(%rip), %xmm5
    maxsd   %xmm5, %xmm3           # ad2 clamped

    movsd   %xmm2, %xmm6
    divsd   %xmm3, %xmm6           # beta

    movsd   40(%r9), %xmm7
    mulsd   32(%r9), %xmm7
    movsd   %xmm2, %xmm8
    divsd   %xmm7, %xmm8           # z

    movsd   L_085(%rip), %xmm9
    subsd   %xmm6, %xmm9           # 0.85-beta
    movsd   L_085(%rip), %xmm10
    subsd   L_075(%rip), %xmm10    # 0.85-0.75
    divsd   %xmm10, %xmm9          # f
    minsd   L_one(%rip), %xmm9
    pxor    %xmm10, %xmm10
    maxsd   %xmm10, %xmm9           # f clamped

    movsd   64(%r9), %xmm10
    movsd   -48(%r9), %xmm11
    comisd  %xmm11, %xmm10          # Q(ii+1,VELX) vs Q(ii-1,VELX)
    jb      .Lflat_vel_true
    movsd   L_one(%rip), %xmm9
    jmp     .Lflat_vel_done
.Lflat_vel_true:
    movsd   L_075(%rip), %xmm12
    subsd   %xmm8, %xmm12           # 0.75-z
    divsd   L_half(%rip), %xmm12    # fz
    minsd   L_one(%rip), %xmm12
    pxor    %xmm13, %xmm13
    maxsd   %xmm13, %xmm12
    maxsd   %xmm12, %xmm9           # f = max(f,fz)
.Lflat_vel_done:
    movsd   FVAL_OFF(%rsp), %xmm14
    minsd   %xmm9, %xmm14
    movsd   %xmm14, FVAL_OFF(%rsp)

    add     $56, %r9
    inc     %r10
    cmp     $3, %r10
    jl      .Lflat_loop

    #============================================================
    # reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    #============================================================
    mov     %r15, %rax
    add     $4, %rax
    imul    $56, %rax
    add     %rbx, %rax
    mov     %rax, %r9            # R2 = &Q(c,0)

    mov     $0, %r10
.Lrec_loop:
    movsd   -112(%r9,%r10,8), %xmm0   # s0
    movsd   -56(%r9,%r10,8), %xmm1    # s1
    movsd   0(%r9,%r10,8), %xmm2      # s2
    movsd   56(%r9,%r10,8), %xmm3     # s3
    movsd   112(%r9,%r10,8), %xmm4    # s4

    # b1
    movsd   %xmm1, %xmm5
    mulsd   L_two(%rip), %xmm5
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6               # t
    movsd   %xmm1, %xmm5
    mulsd   L_four(%rip), %xmm5
    movsd   %xmm0, %xmm7
    subsd   %xmm5, %xmm7
    movsd   %xmm2, %xmm5
    mulsd   L_three(%rip), %xmm5
    addsd   %xmm5, %xmm7                # u
    mulsd   %xmm6, %xmm6
    mulsd   L_thirteen12(%rip), %xmm6
    mulsd   %xmm7, %xmm7
    mulsd   L_025(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, T_OFF(%rsp)          # b1

    # b2
    movsd   %xmm2, %xmm5
    mulsd   L_two(%rip), %xmm5
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6                # t2
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7                # u2
    mulsd   %xmm6, %xmm6
    mulsd   L_thirteen12(%rip), %xmm6
    mulsd   %xmm7, %xmm7
    mulsd   L_025(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, T_OFF+8(%rsp)        # b2

    # b3
    movsd   %xmm3, %xmm5
    mulsd   L_two(%rip), %xmm5
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6                # t3
    movsd   %xmm2, %xmm5
    mulsd   L_three(%rip), %xmm5
    movsd   %xmm3, %xmm7
    mulsd   L_four(%rip), %xmm7
    subsd   %xmm7, %xmm5
    addsd   %xmm4, %xmm5                # u3
    mulsd   %xmm6, %xmm6
    mulsd   L_thirteen12(%rip), %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   L_025(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm6, T_OFF+16(%rsp)       # b3

    # tau
    movsd   T_OFF(%rsp), %xmm5
    movsd   T_OFF+16(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    andpd   abs_mask(%rip), %xmm5
    movsd   %xmm5, T_OFF+24(%rsp)       # tau

    # b1'
    movsd   T_OFF(%rsp), %xmm6
    addsd   L_tiny36(%rip), %xmm6
    movsd   T_OFF+24(%rsp), %xmm5
    divsd   %xmm6, %xmm5
    addsd   L_one(%rip), %xmm5
    movsd   %xmm5, T_OFF(%rsp)
    # b2'
    movsd   T_OFF+8(%rsp), %xmm6
    addsd   L_tiny36(%rip), %xmm6
    movsd   T_OFF+24(%rsp), %xmm5
    divsd   %xmm6, %xmm5
    addsd   L_one(%rip), %xmm5
    movsd   %xmm5, T_OFF+8(%rsp)
    # b3'
    movsd   T_OFF+16(%rsp), %xmm6
    addsd   L_tiny36(%rip), %xmm6
    movsd   T_OFF+24(%rsp), %xmm5
    divsd   %xmm6, %xmm5
    addsd   L_one(%rip), %xmm5
    movsd   %xmm5, T_OFF+16(%rsp)

    # up
    movsd   T_OFF(%rsp), %xmm5
    mulsd   L_w1(%rip), %xmm5           # a1
    movsd   T_OFF+8(%rsp), %xmm6
    mulsd   L_w2(%rip), %xmm6           # a2
    movsd   T_OFF+16(%rsp), %xmm7
    mulsd   L_w3(%rip), %xmm7           # a3
    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    movsd   L_one(%rip), %xmm9
    divsd   %xmm8, %xmm9                # inv

    movsd   %xmm0, %xmm10
    mulsd   L_c1(%rip), %xmm10
    movsd   %xmm1, %xmm11
    mulsd   L_c2(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm2, %xmm11
    mulsd   L_c3(%rip), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   %xmm5, %xmm10
    mulsd   %xmm9, %xmm10

    movsd   %xmm1, %xmm11
    mulsd   L_c4(%rip), %xmm11
    movsd   %xmm2, %xmm12
    mulsd   L_c5(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movsd   %xmm3, %xmm12
    mulsd   L_c1(%rip), %xmm12
    addsd   %xmm12, %xmm11
    mulsd   %xmm6, %xmm11
    mulsd   %xmm9, %xmm11
    addsd   %xmm11, %xmm10

    movsd   %xmm2, %xmm11
    mulsd   L_c1(%rip), %xmm11
    movsd   %xmm3, %xmm12
    mulsd   L_c5(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movsd   %xmm4, %xmm12
    mulsd   L_c4(%rip), %xmm12
    addsd   %xmm12, %xmm11
    mulsd   %xmm7, %xmm11
    mulsd   %xmm9, %xmm11
    addsd   %xmm11, %xmm10               # up_raw

    movsd   FVAL_OFF(%rsp), %xmm13
    mulsd   %xmm13, %xmm10
    movsd   L_one(%rip), %xmm14
    subsd   %xmm13, %xmm14
    movsd   %xmm2, %xmm15
    mulsd   %xmm14, %xmm15
    addsd   %xmm15, %xmm10                # up
    movsd   %xmm10, T_OFF+32(%rsp)

    # um
    movsd   T_OFF(%rsp), %xmm5
    mulsd   L_w3(%rip), %xmm5
    movsd   T_OFF+8(%rsp), %xmm6
    mulsd   L_w2(%rip), %xmm6
    movsd   T_OFF+16(%rsp), %xmm7
    mulsd   L_w1(%rip), %xmm7
    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    movsd   L_one(%rip), %xmm9
    divsd   %xmm8, %xmm9

    movsd   %xmm0, %xmm10
    mulsd   L_c4(%rip), %xmm10
    movsd   %xmm1, %xmm11
    mulsd   L_c5(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm2, %xmm11
    mulsd   L_c1(%rip), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   %xmm5, %xmm10
    mulsd   %xmm9, %xmm10

    movsd   %xmm1, %xmm11
    mulsd   L_c1(%rip), %xmm11
    movsd   %xmm2, %xmm12
    mulsd   L_c5(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movsd   %xmm3, %xmm12
    mulsd   L_c4(%rip), %xmm12
    addsd   %xmm12, %xmm11
    mulsd   %xmm6, %xmm11
    mulsd   %xmm9, %xmm11
    addsd   %xmm11, %xmm10

    movsd   %xmm2, %xmm11
    mulsd   L_c3(%rip), %xmm11
    movsd   %xmm3, %xmm12
    mulsd   L_c2(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movsd   %xmm4, %xmm12
    mulsd   L_c1(%rip), %xmm12
    addsd   %xmm12, %xmm11
    mulsd   %xmm7, %xmm11
    mulsd   %xmm9, %xmm11
    addsd   %xmm11, %xmm10                # um_raw

    movsd   FVAL_OFF(%rsp), %xmm13
    mulsd   %xmm13, %xmm10
    movsd   L_one(%rip), %xmm14
    subsd   %xmm13, %xmm14
    movsd   %xmm2, %xmm15
    mulsd   %xmm14, %xmm15
    addsd   %xmm15, %xmm10                # um
    movsd   %xmm10, T_OFF+40(%rsp)

    # clamp
    movsd   T_OFF+32(%rsp), %xmm0         # up
    subsd   %xmm2, %xmm0                   # up-s2
    movsd   %xmm2, %xmm1
    movsd   T_OFF+40(%rsp), %xmm3
    subsd   %xmm3, %xmm1                    # s2-um
    mulsd   %xmm1, %xmm0
    pxor    %xmm4, %xmm4
    comisd  %xmm4, %xmm0
    jbe     .Lclamp_yes
    jmp     .Lclamp_no
.Lclamp_yes:
    movsd   %xmm2, T_OFF+32(%rsp)
    movsd   %xmm2, T_OFF+40(%rsp)
.Lclamp_no:
    movsd   T_OFF+32(%rsp), %xmm5
    movsd   %xmm5, QP_OFF(%rsp,%r10,8)
    movsd   T_OFF+40(%rsp), %xmm6
    movsd   %xmm6, QM_OFF(%rsp,%r10,8)

    inc     %r10
    cmp     $7, %r10
    jl      .Lrec_loop

    movsd   QP_OFF(%rsp), %xmm0
    movsd   SMALLDENS_OFF(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, QP_OFF(%rsp)

    movsd   QP_OFF+32(%rsp), %xmm0
    movsd   SMALLPRES_OFF(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, QP_OFF+32(%rsp)

    movsd   QM_OFF(%rsp), %xmm0
    movsd   SMALLDENS_OFF(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, QM_OFF(%rsp)

    movsd   QM_OFF+32(%rsp), %xmm0
    movsd   SMALLPRES_OFF(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, QM_OFF+32(%rsp)

    #============================================================
    # face section (only if c >= 0)
    #============================================================
    cmp     $0, %r15
    jl      .Lskip_face

    mov     %r15, %rax
    imul    $40, %rax
    lea     (%r12,%rax), %r9          # F pointer

    # zero-flux small density/pressure check
    mov     $0, %r10
    movsd   TINY_OFF(%rsp), %xmm0

    movsd   PP_OFF(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lchk1_no
    pxor    %xmm2, %xmm2
    comisd  %xmm2, %xmm1
    jbe     .Lchk1_no
    mov     $1, %r10
.Lchk1_no:
    movsd   QM_OFF(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lchk2_no
    pxor    %xmm2, %xmm2
    comisd  %xmm2, %xmm1
    jbe     .Lchk2_no
    mov     $1, %r10
.Lchk2_no:
    movsd   PP_OFF+32(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lchk3_no
    pxor    %xmm2, %xmm2
    comisd  %xmm2, %xmm1
    jbe     .Lchk3_no
    mov     $1, %r10
.Lchk3_no:
    movsd   QM_OFF+32(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lchk4_no
    pxor    %xmm2, %xmm2
    comisd  %xmm2, %xmm1
    jbe     .Lchk4_no
    mov     $1, %r10
.Lchk4_no:

    test    %r10, %r10
    jz      .Lriemann_normal
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   %xmm0, 8(%r9)
    movsd   %xmm0, 16(%r9)
    movsd   %xmm0, 24(%r9)
    movsd   %xmm0, 32(%r9)
    jmp     .Lriemann_done

.Lriemann_normal:
    # hll flag = hybrid && (shock[c] || shock[c+1])
    mov     %r15, %rax
    movq    (%r13,%rax,8), %rcx
    lea     1(%rax), %rdx
    movq    (%r13,%rdx,8), %rsi
    or      %rsi, %rcx
    test    %rbp, %rbp
    jz      .Lhllflag_false
    test    %rcx, %rcx
    jz      .Lhllflag_false
    mov     $1, %r8
    jmp     .Lhllflag_set
.Lhllflag_false:
    mov     $0, %r8
.Lhllflag_set:

    # cL
    movsd   PP_OFF+40(%rsp), %xmm0
    movsd   PP_OFF+32(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   PP_OFF(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, T_OFF+200(%rsp)
    # cR
    movsd   QM_OFF+40(%rsp), %xmm0
    movsd   QM_OFF+32(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   QM_OFF(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, T_OFF+208(%rsp)

    movsd   PP_OFF+8(%rsp), %xmm0
    movsd   T_OFF+200(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    movsd   QM_OFF+8(%rsp), %xmm0
    movsd   T_OFF+208(%rsp), %xmm1
    movsd   %xmm0, %xmm4
    subsd   %xmm1, %xmm4
    movsd   %xmm0, %xmm5
    addsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    minsd   %xmm4, %xmm6
    movsd   %xmm6, T_OFF+216(%rsp)       # SL
    movsd   %xmm3, %xmm7
    maxsd   %xmm5, %xmm7
    movsd   %xmm7, T_OFF+224(%rsp)       # SR

    movsd   PP_OFF+8(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   PP_OFF+16(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   PP_OFF+24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, T_OFF+232(%rsp)       # u2L

    movsd   QM_OFF+8(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   QM_OFF+16(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   QM_OFF+24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, T_OFF+240(%rsp)       # u2R

    # UL
    movsd   PP_OFF(%rsp), %xmm0
    movsd   %xmm0, T_OFF(%rsp)
    movsd   PP_OFF+8(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, T_OFF+8(%rsp)
    movsd   PP_OFF+16(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, T_OFF+16(%rsp)
    movsd   PP_OFF+24(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, T_OFF+24(%rsp)
    movsd   T_OFF+232(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    mulsd   L_half(%rip), %xmm1
    movsd   PP_OFF+48(%rsp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, T_OFF+32(%rsp)

    # UR
    movsd   QM_OFF(%rsp), %xmm0
    movsd   %xmm0, T_OFF+40(%rsp)
    movsd   QM_OFF+8(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, T_OFF+48(%rsp)
    movsd   QM_OFF+16(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, T_OFF+56(%rsp)
    movsd   QM_OFF+24(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, T_OFF+64(%rsp)
    movsd   T_OFF+240(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    mulsd   L_half(%rip), %xmm1
    movsd   QM_OFF+48(%rsp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, T_OFF+72(%rsp)

    # FL
    movsd   T_OFF+8(%rsp), %xmm0
    movsd   %xmm0, T_OFF+80(%rsp)
    movsd   PP_OFF+8(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   PP_OFF+32(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, T_OFF+88(%rsp)
    movsd   PP_OFF+16(%rsp), %xmm2
    movsd   %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, T_OFF+96(%rsp)
    movsd   PP_OFF+24(%rsp), %xmm2
    movsd   %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, T_OFF+104(%rsp)
    movsd   T_OFF+32(%rsp), %xmm2
    movsd   PP_OFF+32(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, T_OFF+112(%rsp)

    # FR
    movsd   T_OFF+48(%rsp), %xmm0
    movsd   %xmm0, T_OFF+120(%rsp)
    movsd   QM_OFF+8(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   QM_OFF+32(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, T_OFF+128(%rsp)
    movsd   QM_OFF+16(%rsp), %xmm2
    movsd   %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, T_OFF+136(%rsp)
    movsd   QM_OFF+24(%rsp), %xmm2
    movsd   %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, T_OFF+144(%rsp)
    movsd   T_OFF+72(%rsp), %xmm2
    movsd   QM_OFF+32(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, T_OFF+152(%rsp)

    test    %r8, %r8
    jz      .Lhllc

    # ---- HLL ----
    movsd   T_OFF+216(%rsp), %xmm0
    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lhll_useFL
    movsd   T_OFF+224(%rsp), %xmm0
    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      .Lhll_useFR

    movsd   T_OFF+224(%rsp), %xmm10
    movsd   T_OFF+216(%rsp), %xmm11
    movsd   %xmm10, %xmm12
    subsd   %xmm11, %xmm12
    movsd   %xmm10, %xmm13
    mulsd   %xmm11, %xmm13
    mov     $0, %r10
.Lhll_avg_lp:
    movsd   T_OFF+80(%rsp,%r10,8), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   T_OFF+120(%rsp,%r10,8), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   T_OFF+40(%rsp,%r10,8), %xmm2
    movsd   T_OFF(%rsp,%r10,8), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm13, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm12, %xmm0
    movsd   %xmm0, (%r9,%r10,8)
    inc     %r10
    cmp     $5, %r10
    jl      .Lhll_avg_lp
    jmp     .Lriemann_done

.Lhll_useFL:
    mov     $0, %r10
.Lhll_useFL_lp:
    movsd   T_OFF+80(%rsp,%r10,8), %xmm0
    movsd   %xmm0, (%r9,%r10,8)
    inc     %r10
    cmp     $5, %r10
    jl      .Lhll_useFL_lp
    jmp     .Lriemann_done

.Lhll_useFR:
    mov     $0, %r10
.Lhll_useFR_lp:
    movsd   T_OFF+120(%rsp,%r10,8), %xmm0
    movsd   %xmm0, (%r9,%r10,8)
    inc     %r10
    cmp     $5, %r10
    jl      .Lhll_useFR_lp
    jmp     .Lriemann_done

.Lhllc:
    movsd   T_OFF+216(%rsp), %xmm0
    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lhllc_useFL

    movsd   T_OFF+224(%rsp), %xmm0
    movsd   QM_OFF+8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, T_OFF+272(%rsp)        # nR

    movsd   T_OFF+216(%rsp), %xmm2
    movsd   PP_OFF+8(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   %xmm2, T_OFF+256(%rsp)        # nL

    movsd   QM_OFF(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   %xmm0, %xmm4                   # rR*uR*nR

    movsd   PP_OFF(%rsp), %xmm5
    mulsd   %xmm3, %xmm5
    mulsd   %xmm2, %xmm5                   # rL*uL*nL

    subsd   %xmm5, %xmm4
    movsd   PP_OFF+32(%rsp), %xmm6
    addsd   %xmm6, %xmm4
    movsd   QM_OFF+32(%rsp), %xmm7
    subsd   %xmm7, %xmm4                   # numerator

    movsd   QM_OFF(%rsp), %xmm6
    mulsd   %xmm0, %xmm6
    movsd   PP_OFF(%rsp), %xmm7
    mulsd   %xmm2, %xmm7
    subsd   %xmm7, %xmm6                    # denom

    divsd   %xmm6, %xmm4                     # qs
    movsd   %xmm4, T_OFF+248(%rsp)

    movsd   T_OFF+216(%rsp), %xmm0
    subsd   %xmm4, %xmm0
    movsd   %xmm0, T_OFF+264(%rsp)           # dL
    movsd   T_OFF+224(%rsp), %xmm1
    subsd   %xmm4, %xmm1
    movsd   %xmm1, T_OFF+280(%rsp)           # dR

    movsd   PP_OFF(%rsp), %xmm2
    movsd   T_OFF+256(%rsp), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   %xmm4, %xmm5
    movsd   PP_OFF+8(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm5, %xmm2
    movsd   PP_OFF+32(%rsp), %xmm6
    addsd   %xmm6, %xmm2
    movsd   %xmm2, T_OFF+288(%rsp)           # ps

    pxor    %xmm0, %xmm0
    comisd  %xmm0, %xmm4
    jae     .Lhllc_qspos

    movsd   T_OFF+224(%rsp), %xmm0
    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lhllc_useFR
    jmp     .Lhllc_useFR2

.Lhllc_qspos:
    movsd   T_OFF+256(%rsp), %xmm0
    movsd   T_OFF+264(%rsp), %xmm1
    movsd   T_OFF(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, T_OFF+160(%rsp)
    movsd   %xmm2, %xmm3
    movsd   T_OFF+248(%rsp), %xmm6
    mulsd   %xmm6, %xmm3
    movsd   %xmm3, T_OFF+168(%rsp)

    movsd   T_OFF+16(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, T_OFF+176(%rsp)

    movsd   T_OFF+24(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, T_OFF+184(%rsp)

    movsd   T_OFF+32(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   T_OFF+288(%rsp), %xmm3
    movsd   T_OFF+248(%rsp), %xmm6
    mulsd   %xmm6, %xmm3
    movsd   PP_OFF+32(%rsp), %xmm4
    mulsd   PP_OFF+8(%rsp), %xmm4
    subsd   %xmm4, %xmm3
    divsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, T_OFF+192(%rsp)

    movsd   T_OFF+216(%rsp), %xmm15
    mov     $0, %r10
.Lhllc_finL_lp:
    movsd   T_OFF+160(%rsp,%r10,8), %xmm0
    movsd   T_OFF(%rsp,%r10,8), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   T_OFF+80(%rsp,%r10,8), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r9,%r10,8)
    inc     %r10
    cmp     $5, %r10
    jl      .Lhllc_finL_lp
    jmp     .Lriemann_done

.Lhllc_useFR:
    movsd   T_OFF+272(%rsp), %xmm0
    movsd   T_OFF+280(%rsp), %xmm1
    movsd   T_OFF+40(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, T_OFF+160(%rsp)
    movsd   %xmm2, %xmm3
    movsd   T_OFF+248(%rsp), %xmm6
    mulsd   %xmm6, %xmm3
    movsd   %xmm3, T_OFF+168(%rsp)

    movsd   T_OFF+56(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, T_OFF+176(%rsp)

    movsd   T_OFF+64(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, T_OFF+184(%rsp)

    movsd   T_OFF+72(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   T_OFF+288(%rsp), %xmm3
    movsd   T_OFF+248(%rsp), %xmm6
    mulsd   %xmm6, %xmm3
    movsd   QM_OFF+32(%rsp), %xmm4
    mulsd   QM_OFF+8(%rsp), %xmm4
    subsd   %xmm4, %xmm3
    divsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, T_OFF+192(%rsp)

    movsd   T_OFF+224(%rsp), %xmm15
    mov     $0, %r10
.Lhllc_finR_lp:
    movsd   T_OFF+160(%rsp,%r10,8), %xmm0
    movsd   T_OFF+40(%rsp,%r10,8), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   T_OFF+120(%rsp,%r10,8), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r9,%r10,8)
    inc     %r10
    cmp     $5, %r10
    jl      .Lhllc_finR_lp
    jmp     .Lriemann_done

.Lhllc_useFR2:
    mov     $0, %r10
.Lhllc_useFR2_lp:
    movsd   T_OFF+120(%rsp,%r10,8), %xmm0
    movsd   %xmm0, (%r9,%r10,8)
    inc     %r10
    cmp     $5, %r10
    jl      .Lhllc_useFR2_lp
    jmp     .Lriemann_done

.Lhllc_useFL:
    mov     $0, %r10
.Lhllc_useFL_lp:
    movsd   T_OFF+80(%rsp,%r10,8), %xmm0
    movsd   %xmm0, (%r9,%r10,8)
    inc     %r10
    cmp     $5, %r10
    jl      .Lhllc_useFL_lp

.Lriemann_done:
    # ---- viscosity ----
    mov     %r15, %rax
    add     $3, %rax
    imul    $56, %rax
    add     %rbx, %rax
    mov     %rax, %r10           # a = &Q(c-1,0)

    mov     %r15, %rax
    add     $4, %rax
    imul    $56, %rax
    add     %rbx, %rax
    mov     %rax, %r11           # b = &Q(c,0)

    movsd   8(%r10), %xmm0
    movsd   8(%r11), %xmm1
    subsd   %xmm1, %xmm0           # d
    pxor    %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   CVISC_OFF(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, T_OFF+296(%rsp) # avisc

    movsd   8(%r10), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%r10), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%r10), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   L_half(%rip), %xmm1
    movsd   0(%r10), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   48(%r10), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, T_OFF+304(%rsp) # ea

    movsd   8(%r11), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%r11), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%r11), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   L_half(%rip), %xmm1
    movsd   0(%r11), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   48(%r11), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, T_OFF+312(%rsp) # eb

    movsd   0(%r10), %xmm0
    movsd   0(%r11), %xmm1
    subsd   %xmm1, %xmm0
    movsd   T_OFF+296(%rsp), %xmm2
    mulsd   %xmm2, %xmm0
    movsd   0(%r9), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%r9)

    movsd   0(%r10), %xmm0
    movsd   8(%r10), %xmm3
    mulsd   %xmm3, %xmm0
    movsd   0(%r11), %xmm1
    movsd   8(%r11), %xmm3
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    movsd   T_OFF+296(%rsp), %xmm2
    mulsd   %xmm2, %xmm0
    movsd   8(%r9), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r9)

    movsd   0(%r10), %xmm0
    movsd   16(%r10), %xmm3
    mulsd   %xmm3, %xmm0
    movsd   0(%r11), %xmm1
    movsd   16(%r11), %xmm3
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    movsd   T_OFF+296(%rsp), %xmm2
    mulsd   %xmm2, %xmm0
    movsd   16(%r9), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%r9)

    movsd   0(%r10), %xmm0
    movsd   24(%r10), %xmm3
    mulsd   %xmm3, %xmm0
    movsd   0(%r11), %xmm1
    movsd   24(%r11), %xmm3
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    movsd   T_OFF+296(%rsp), %xmm2
    mulsd   %xmm2, %xmm0
    movsd   24(%r9), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%r9)

    movsd   T_OFF+304(%rsp), %xmm0
    movsd   T_OFF+312(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   T_OFF+296(%rsp), %xmm2
    mulsd   %xmm2, %xmm0
    movsd   32(%r9), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r9)

.Lskip_face:
    # prevp = qp
    mov     $0, %rax
.Lcopy_prevp:
    movsd   QP_OFF(%rsp,%rax,8), %xmm0
    movsd   %xmm0, PP_OFF(%rsp,%rax,8)
    inc     %rax
    cmp     $7, %rax
    jl      .Lcopy_prevp

    inc     %r15
    jmp     .Lloop

.Lloop_end:
    add     $FRAME_SIZE, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .align 8
L_one:          .double 1.0
L_085:          .double 0.85
L_075:          .double 0.75
L_tiny99:       .double 1e-99
L_half:         .double 0.5
L_two:          .double 2.0
L_three:        .double 3.0
L_four:         .double 4.0
L_025:          .double 0.25
L_thirteen12:   .double 1.0833333333333333
L_tiny36:       .double 1e-36
L_w1:           .double 0.1
L_w2:           .double 0.6
L_w3:           .double 0.3
L_c1:           .double 0.3333333333333333
L_c2:           .double -1.1666666666666667
L_c3:           .double 1.8333333333333333
L_c4:           .double -0.16666666666666666
L_c5:           .double 0.8333333333333334
