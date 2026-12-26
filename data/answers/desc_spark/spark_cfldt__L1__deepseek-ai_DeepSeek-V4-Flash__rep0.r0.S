    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # rdi = n (long)
    # rsi = q (const double*)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)

    # We will use:
    #   ymm0  <-  dx broadcast
    #   xmm1  <-  cfl
    #   xmm2  <-  maxrate accumulator (init 0)
    #   xmm3  <-  tmp
    #   xmm4  <-  tmp
    #   xmm5  <-  tmp
    #   xmm6  <-  1.0 / dx
    #   xmm7  <-  ...
    # The array layout: density, u, v, w, pressure, gamma, eint — 7 per cell.

    vbroadcastsd %xmm0, %ymm0      # broadcast dx to ymm0
    vmovapd %ymm0, %ymm7
    vmovsd %xmm1, %xmm0, %xmm0     # keep cfl in xmm0, but we'll use xmm1 location

    # Compute reciprocal of dx (1/dx) in xmm7
    vmovsd .L_1_0(%rip), %xmm7     # load 1.0
    vdivsd %xmm0, %xmm7, %xmm7     # 1.0 / dx   => xmm7
    vbroadcastsd %xmm7, %ymm7      # broadcast to ymm7

    pxor %xmm2, %xmm2              # maxrate = 0.0 (xmm2)
    vxorpd %ymm2, %ymm2, %ymm2     # clear ymm2 (maxrate)

    test %rdi, %rdi
    jle .L_done                   # if n<=0 -> done (should not happen per spec)

    xor %eax, %eax                # loop counter i = 0

.L_loop:
    # load the 7 doubles for cell i into registers
    lea (%rsi,%rax,8), %r8       # r8 = &q[7*i]
    vmovupd (%r8), %ymm3         # density, u, v, w, pressure, gamma (keep only first 6? But we need 7th? we'll load full for simplicity; v,w ignored)
    # Actually we only need rho, u, p, gamma at positions 0,1,4,5 within 8 doubles. So those are in low lane of ymm3[0,1,4,5] (but the 7 are sequential)
    # We'll simply reference memory by offsets: rho = 0, u=1, p=4, gamma=5

    vmovsd (%r8), %xmm4          # rho
    vmovsd 8(%r8), %xmm5         # u
    vmovsd 32(%r8), %xmm6        # p
    vmovsd 40(%r8), %xmm0        # gamma

    # compute с = sqrt(gamma * p / rho)
    vmulsd %xmm0, %xmm6, %xmm0   # gamma * p
    vdivsd %xmm4, %xmm0, %xmm0   # (gamma*p)/rho
    vsqrtsd %xmm0, %xmm0, %xmm0  # sqrt(...)

    # |u| + that
    vandpd .L_abs_mask(%rip), %xmm5, %xmm5   # |u|
    vaddsd %xmm0, %xmm5, %xmm0   # |u| + c

    # multiply by (1/dx)
    vmulsd %xmm7, %xmm0, %xmm0   # rate

    # compare with maxrate
    vcomisd %xmm2, %xmm0
    jbe .L_skip_update
    vmovapd %xmm0, %xmm2         # maxrate = rate
.L_skip_update:

    inc %rax
    cmp %rdi, %rax
    jl  .L_loop

.L_done:
    # if maxrate == 0 -> return DBL_MAX
    vxorpd %xmm3, %xmm3, %xmm3
    vcomisd %xmm3, %xmm2
    jne .L_normal

    # return DBL_MAX (largest double)
    movabs $0x7FEFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0
    jmp .L_return

.L_normal:
    # return cfl / maxrate
    vmovsd %xmm1, %xmm0, %xmm0   # cfl
    vdivsd %xmm2, %xmm0, %xmm0

.L_return:
    vzeroupper
    ret

    .section .rodata
.L_1_0:
    .double 1.0
.L_abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .size spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
