.section .rodata
.align 16
const_0p5:   .double 0.5
const_m0p1:  .double -0.1

.section .text
.align 16
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # rdi = n (long)
    # rsi = q (const double*)
    # xmm0 = tiny (double)
    # rdx = shock (long*)

    # Load constants: 0.5 -> xmm1, -0.1 -> xmm3
    vmovsd const_0p5(%rip), %xmm1
    vmovsd const_m0p1(%rip), %xmm3

    # Load absolute-value mask (0x7fffffffffffffff) into xmm2
    movabs $0x7fffffffffffffff, %rax
    vmovq %rax, %xmm2

    # Initialize base pointers for cells i-1, i, i+1 (i=0)
    # cell -1: q + 0*56
    # cell  0: q + 1*56
    # cell  1: q + 2*56
    mov %rsi, %r8
    lea 56(%rsi), %r9
    lea 112(%rsi), %r10

    # Loop index i in rcx
    xor %rcx, %rcx

.Lloop:
    cmp %rdi, %rcx
    jge .Lend

    # Load cell i-1 (base %r8)
    vmovsd (%r8), %xmm4          # rho_im1
    vmovsd 8(%r8), %xmm5         # u_im1
    vmovsd 32(%r8), %xmm6        # p_im1
    vmovsd 40(%r8), %xmm7        # gamma_im1

    # Load cell i (base %r9)
    vmovsd (%r9), %xmm8          # rho_i
    vmovsd 32(%r9), %xmm10       # p_i
    vmovsd 40(%r9), %xmm11       # gamma_i

    # Load cell i+1 (base %r10)
    vmovsd (%r10), %xmm12        # rho_ip1
    vmovsd 8(%r10), %xmm13       # u_ip1
    vmovsd 32(%r10), %xmm14      # p_ip1
    vmovsd 40(%r10), %xmm15      # gamma_ip1

    # max(rho, tiny) for three cells
    vmaxsd %xmm0, %xmm4, %xmm4
    vmaxsd %xmm0, %xmm8, %xmm8
    vmaxsd %xmm0, %xmm12, %xmm12

    # c = sqrt(gamma * p / max_rho)
    # cell i-1
    vmulsd %xmm6, %xmm7, %xmm7
    vdivsd %xmm4, %xmm7, %xmm7
    vsqrtsd %xmm7, %xmm7, %xmm7

    # cell i
    vmulsd %xmm10, %xmm11, %xmm11
    vdivsd %xmm8, %xmm11, %xmm11
    vsqrtsd %xmm11, %xmm11, %xmm11

    # cell i+1
    vmulsd %xmm14, %xmm15, %xmm15
    vdivsd %xmm12, %xmm15, %xmm15
    vsqrtsd %xmm15, %xmm15, %xmm15

    # c_min = min(c_im1, c_i, c_ip1)
    vminsd %xmm11, %xmm7, %xmm7
    vminsd %xmm15, %xmm7, %xmm7

    # p_min = min(p_im1, p_i, p_ip1)
    vminsd %xmm10, %xmm6, %xmm10
    vminsd %xmm14, %xmm10, %xmm10

    # G = 0.5 * |p_ip1 - p_im1|
    vsubsd %xmm6, %xmm14, %xmm6
    vandpd %xmm2, %xmm6, %xmm6
    vmulsd %xmm1, %xmm6, %xmm6

    # D = 0.5 * (u_ip1 - u_im1)
    vsubsd %xmm5, %xmm13, %xmm5
    vmulsd %xmm1, %xmm5, %xmm5

    # cond1: G >= 0.5 * p_min
    vmulsd %xmm1, %xmm10, %xmm10
    vcmpgesd %xmm10, %xmm6, %xmm6

    # cond2: D <= -0.1 * c_min
    vmulsd %xmm3, %xmm7, %xmm7
    vcmplesd %xmm7, %xmm5, %xmm5

    # Combine conditions
    vandpd %xmm6, %xmm5, %xmm5

    # Convert to integer 1 or 0
    vmovq %xmm5, %rax
    sar $63, %rax
    neg %rax

    # Store result
    mov %rax, (%rdx, %rcx, 8)

    # Advance pointers by one cell (56 bytes = 7*8)
    add $56, %r8
    add $56, %r9
    add $56, %r10

    inc %rcx
    jmp .Lloop

.Lend:
    ret
.size spark_shockdetect, .-spark_shockdetect
