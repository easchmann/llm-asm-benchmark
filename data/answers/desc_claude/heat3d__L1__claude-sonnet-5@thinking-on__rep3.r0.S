.section .rodata
.align 8
const_0125:
    .double 0.125

.section .text
.globl heat3d
.type heat3d,@function
heat3d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    push    %rbp
    movq    %rsp, %rbp
    sub     $112, %rsp

    # Stack layout (offsets from %rbp):
    #  -8   passes remaining (2*tsteps)
    # -16   src_cur
    # -24   dst_cur
    # -32   m (n-2)
    # -40   i counter
    # -48   j counter
    # -56   k counter
    # -64   piS  (i-plane base pointer, src)
    # -72   piD  (i-plane base pointer, dst)
    # -80   pjS  (j-row base pointer, src)
    # -88   pjD  (j-row base pointer, dst)
    # -96   pc   (current element pointer, src)
    # -104  pd   (current element pointer, dst)

    movq    %rdx, -16(%rbp)        # src_cur = A
    movq    %rcx, -24(%rbp)        # dst_cur = B

    movq    %rdi, %rax
    addq    %rax, %rax             # passes = 2 * tsteps
    movq    %rax, -8(%rbp)

    movq    %rsi, %r10
    shlq    $3, %r10                # strideJ = n*8  (bytes)

    movq    %rsi, %r11
    imulq   %rsi, %r11              # n*n
    shlq    $3, %r11                 # strideI = n*n*8 (bytes)

    movq    %rsi, %rax
    subq    $2, %rax                 # m = n-2
    movq    %rax, -32(%rbp)

.Lpass_loop:
    movq    -8(%rbp), %rax
    testq   %rax, %rax
    jz      .Ldone
    decq    %rax
    movq    %rax, -8(%rbp)

    movq    -16(%rbp), %rax
    addq    %r11, %rax
    movq    %rax, -64(%rbp)          # piS = src_cur + strideI (i=1)

    movq    -24(%rbp), %rax
    addq    %r11, %rax
    movq    %rax, -72(%rbp)          # piD = dst_cur + strideI

    movq    -32(%rbp), %rax
    movq    %rax, -40(%rbp)          # icnt = m

.Li_loop:
    movq    -40(%rbp), %rax
    testq   %rax, %rax
    jz      .Li_done
    decq    %rax
    movq    %rax, -40(%rbp)

    movq    -64(%rbp), %rax
    addq    %r10, %rax
    movq    %rax, -80(%rbp)          # pjS = piS + strideJ (j=1)

    movq    -72(%rbp), %rax
    addq    %r10, %rax
    movq    %rax, -88(%rbp)          # pjD = piD + strideJ

    movq    -32(%rbp), %rax
    movq    %rax, -48(%rbp)          # jcnt = m

.Lj_loop:
    movq    -48(%rbp), %rax
    testq   %rax, %rax
    jz      .Lj_done
    decq    %rax
    movq    %rax, -48(%rbp)

    movq    -80(%rbp), %rax
    addq    $8, %rax
    movq    %rax, -96(%rbp)          # pc = pjS + 8 (k=1)

    movq    -88(%rbp), %rax
    addq    $8, %rax
    movq    %rax, -104(%rbp)         # pd = pjD + 8

    movq    -32(%rbp), %rax
    movq    %rax, -56(%rbp)          # kcnt = m

.Lk_loop:
    movq    -56(%rbp), %rax
    testq   %rax, %rax
    jz      .Lk_done
    decq    %rax
    movq    %rax, -56(%rbp)

    movq    -96(%rbp), %rax          # rax = pc
    movsd   (%rax), %xmm0             # c = center value

    # ---- i term ----
    movsd   (%rax,%r11,1), %xmm1      # ip1
    movq    %rax, %rdx
    subq    %r11, %rdx
    movsd   (%rdx), %xmm2             # im1
    addsd   %xmm2, %xmm1              # ip1+im1
    movsd   %xmm0, %xmm3
    addsd   %xmm0, %xmm3              # 2*c
    subsd   %xmm3, %xmm1              # ip1+im1-2c
    mulsd   const_0125(%rip), %xmm1
    movsd   %xmm0, %xmm7              # res = c
    addsd   %xmm1, %xmm7

    # ---- j term ----
    movsd   (%rax,%r10,1), %xmm1      # jp1
    movq    %rax, %rdx
    subq    %r10, %rdx
    movsd   (%rdx), %xmm2             # jm1
    addsd   %xmm2, %xmm1
    movsd   %xmm0, %xmm3
    addsd   %xmm0, %xmm3
    subsd   %xmm3, %xmm1
    mulsd   const_0125(%rip), %xmm1
    addsd   %xmm1, %xmm7

    # ---- k term ----
    movsd   8(%rax), %xmm1            # kp1
    movsd   -8(%rax), %xmm2           # km1
    addsd   %xmm2, %xmm1
    movsd   %xmm0, %xmm3
    addsd   %xmm0, %xmm3
    subsd   %xmm3, %xmm1
    mulsd   const_0125(%rip), %xmm1
    addsd   %xmm1, %xmm7

    movq    -104(%rbp), %rcx
    movsd   %xmm7, (%rcx)

    addq    $8, %rax
    movq    %rax, -96(%rbp)
    addq    $8, %rcx
    movq    %rcx, -104(%rbp)

    jmp     .Lk_loop
.Lk_done:

    movq    -80(%rbp), %rax
    addq    %r10, %rax
    movq    %rax, -80(%rbp)

    movq    -88(%rbp), %rax
    addq    %r10, %rax
    movq    %rax, -88(%rbp)

    jmp     .Lj_loop
.Lj_done:

    movq    -64(%rbp), %rax
    addq    %r11, %rax
    movq    %rax, -64(%rbp)

    movq    -72(%rbp), %rax
    addq    %r11, %rax
    movq    %rax, -72(%rbp)

    jmp     .Li_loop
.Li_done:

    movq    -16(%rbp), %rax
    movq    -24(%rbp), %rcx
    movq    %rcx, -16(%rbp)
    movq    %rax, -24(%rbp)

    jmp     .Lpass_loop

.Ldone:
    movq    %rbp, %rsp
    pop     %rbp
    ret
.size heat3d, .-heat3d
