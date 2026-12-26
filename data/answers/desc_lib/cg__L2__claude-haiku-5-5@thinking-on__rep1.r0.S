# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
# GNU as, AT&T syntax, x86-64 SysV. Uses SSE2 scalar ops only.

    .text
    .globl  cg
    .type   cg, @function

# Stack frame layout (offsets from %rsp after prologue)
    .set OFF_NX,   0
    .set OFF_NY,   8
    .set OFF_NZ,   16
    .set OFF_S,    24      # ny*nz
    .set OFF_NTOT, 32      # nx*ny*nz
    .set OFF_ITER, 40
    .set OFF_BP,   48
    .set OFF_XP,   56
    .set OFF_RP,   64
    .set OFF_PP,   72
    .set OFF_QP,   80
    .set FRAME,    88      # work argument is at FRAME+8(%rsp) on entry

# MATVEC: q = A * u
#   input  u   in %rsi  (double *)
#   output q   in %rdi  (double *)
#   clobbers rax, rdx, r8, r9, r10, r11, xmm0, xmm1, xmm15
    .macro MATVEC
        movabs  $0x4018000000000000, %r11     # 6.0
        movq    %r11, %xmm15
        xorl    %eax, %eax                    # i = 0
.Lmi\@:
        cmpq    OFF_NX(%rsp), %rax
        jge     .Lmd\@
        xorl    %edx, %edx                    # j = 0
.Lmj\@:
        cmpq    OFF_NY(%rsp), %rdx
        jge     .Lmji\@
        movq    %rax, %r9
        imulq   OFF_S(%rsp), %r9              # i*ny*nz
        movq    %rdx, %r10
        imulq   OFF_NZ(%rsp), %r10            # j*nz
        addq    %r10, %r9                     # c0
        xorl    %r8d, %r8d                    # k = 0
.Lmk\@:
        cmpq    OFF_NZ(%rsp), %r8
        jge     .Lmki\@
        leaq    (%r9,%r8), %r10               # c = c0 + k
        xorpd   %xmm0, %xmm0                  # neighbour sum

        # i-1
        testq   %rax, %rax
        jz      .La1\@
        movq    %r10, %r11
        subq    OFF_S(%rsp), %r11
        addsd   (%rsi,%r11,8), %xmm0
.La1\@:
        # i+1
        leaq    1(%rax), %r11
        cmpq    OFF_NX(%rsp), %r11
        jge     .La2\@
        movq    %r10, %r11
        addq    OFF_S(%rsp), %r11
        addsd   (%rsi,%r11,8), %xmm0
.La2\@:
        # j-1
        testq   %rdx, %rdx
        jz      .La3\@
        movq    %r10, %r11
        subq    OFF_NZ(%rsp), %r11
        addsd   (%rsi,%r11,8), %xmm0
.La3\@:
        # j+1
        leaq    1(%rdx), %r11
        cmpq    OFF_NY(%rsp), %r11
        jge     .La4\@
        movq    %r10, %r11
        addq    OFF_NZ(%rsp), %r11
        addsd   (%rsi,%r11,8), %xmm0
.La4\@:
        # k-1
        testq   %r8, %r8
        jz      .La5\@
        leaq    -1(%r10), %r11
        addsd   (%rsi,%r11,8), %xmm0
.La5\@:
        # k+1
        leaq    1(%r8), %r11
        cmpq    OFF_NZ(%rsp), %r11
        jge     .La6\@
        leaq    1(%r10), %r11
        addsd   (%rsi,%r11,8), %xmm0
.La6\@:
        movsd   (%rsi,%r10,8), %xmm1
        mulsd   %xmm15, %xmm1                 # 6*u[c]
        subsd   %xmm0, %xmm1                  # - neighbours
        movsd   %xmm1, (%rdi,%r10,8)
        incq    %r8
        jmp     .Lmk\@
.Lmki\@:
        incq    %rdx
        jmp     .Lmj\@
.Lmji\@:
        incq    %rax
        jmp     .Lmi\@
.Lmd\@:
    .endm

cg:
    subq    $FRAME, %rsp

    movq    %rdi, OFF_NX(%rsp)
    movq    %rsi, OFF_NY(%rsp)
    movq    %rdx, OFF_NZ(%rsp)
    movq    %rcx, OFF_ITER(%rsp)
    movq    %r8,  OFF_BP(%rsp)
    movq    %r9,  OFF_XP(%rsp)
    movq    FRAME+8(%rsp), %rax               # work
    movq    %rax, OFF_RP(%rsp)

    movq    %rsi, %rax
    imulq   %rdx, %rax                        # s = ny*nz
    movq    %rax, OFF_S(%rsp)
    imulq   OFF_NX(%rsp), %rax                # N = nx*ny*nz
    movq    %rax, OFF_NTOT(%rsp)

    movq    OFF_RP(%rsp), %rdx
    leaq    (%rdx,%rax,8), %r10               # p = work + N
    movq    %r10, OFF_PP(%rsp)
    leaq    (%r10,%rax,8), %r11               # q = work + 2N
    movq    %r11, OFF_QP(%rsp)

    # q = A x0
    movq    OFF_XP(%rsp), %rsi
    movq    OFF_QP(%rsp), %rdi
    MATVEC

    # r0 = b - q ; p0 = r0 ; rho = r0.r0
    pxor    %xmm10, %xmm10
    xorl    %eax, %eax
    movq    OFF_NTOT(%rsp), %rcx
    movq    OFF_BP(%rsp), %rsi
    movq    OFF_QP(%rsp), %rdi
    movq    OFF_RP(%rsp), %rdx
    movq    OFF_PP(%rsp), %r8
.Linit:
    cmpq    %rcx, %rax
    jge     .Linit_done
    movsd   (%rsi,%rax,8), %xmm0
    subsd   (%rdi,%rax,8), %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
    movsd   %xmm0, (%r8,%rax,8)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm10
    incq    %rax
    jmp     .Linit
.Linit_done:

.Lmain:
    cmpq    $0, OFF_ITER(%rsp)
    jle     .Lfinish
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm10                     # rho == 0 ?
    je      .Lfinish

    # q = A p
    movq    OFF_PP(%rsp), %rsi
    movq    OFF_QP(%rsp), %rdi
    MATVEC

    # pAp = p.q
    xorl    %eax, %eax
    movq    OFF_NTOT(%rsp), %rcx
    movq    OFF_PP(%rsp), %rsi
    movq    OFF_QP(%rsp), %rdi
    pxor    %xmm11, %xmm11
.Lpap:
    cmpq    %rcx, %rax
    jge     .Lpap_done
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   (%rdi,%rax,8), %xmm0
    addsd   %xmm0, %xmm11
    incq    %rax
    jmp     .Lpap
.Lpap_done:

    # alpha = rho / pAp  -> xmm12
    movapd  %xmm10, %xmm12
    divsd   %xmm11, %xmm12

    # x += alpha p ; r -= alpha q ; rnew = r.r -> xmm14
    xorl    %eax, %eax
    movq    OFF_NTOT(%rsp), %rcx
    movq    OFF_XP(%rsp), %r8
    movq    OFF_PP(%rsp), %rsi
    movq    OFF_QP(%rsp), %rdi
    movq    OFF_RP(%rsp), %rdx
    pxor    %xmm14, %xmm14
.Lupd:
    cmpq    %rcx, %rax
    jge     .Lupd_done
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   %xmm12, %xmm0
    addsd   (%r8,%rax,8), %xmm0
    movsd   %xmm0, (%r8,%rax,8)
    movsd   (%rdi,%rax,8), %xmm1
    mulsd   %xmm12, %xmm1
    movsd   (%rdx,%rax,8), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx,%rax,8)
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm14
    incq    %rax
    jmp     .Lupd
.Lupd_done:

    # beta = rnew / rho -> xmm13 ; rho = rnew
    movapd  %xmm14, %xmm13
    divsd   %xmm10, %xmm13
    movapd  %xmm14, %xmm10

    # p = r + beta p
    xorl    %eax, %eax
    movq    OFF_NTOT(%rsp), %rcx
    movq    OFF_PP(%rsp), %rsi
    movq    OFF_RP(%rsp), %rdi
.Lpupd:
    cmpq    %rcx, %rax
    jge     .Lpupd_done
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   %xmm13, %xmm0
    addsd   (%rdi,%rax,8), %xmm0
    movsd   %xmm0, (%rsi,%rax,8)
    incq    %rax
    jmp     .Lpupd
.Lpupd_done:

    decq    OFF_ITER(%rsp)
    jmp     .Lmain

.Lfinish:
    movapd  %xmm10, %xmm0                     # return r^T r
    addq    $FRAME, %rsp
    ret

    .size   cg, .-cg

    .section .note.GNU-stack,"",@progbits
