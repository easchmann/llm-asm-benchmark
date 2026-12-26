# void heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 SysV. Uses AVX (256-bit) only, no AVX-512.
#
# Register map:
#   rdi (saved in reg) : remaining half-steps (2*tsteps)
#   rsi : n-1                (used as loop bound and for 8*n addressing)
#   rdx : source array base  (swapped with rcx each half-step)
#   rcx : destination array base
#   r15 : 8*n*n (stride of one i-plane)
#   r8  : i, r9 : j, r10 : k
#   r11 : 1 + ((n-2) & -4)   (end of vectorized k range)
#   rax : source line base (i, j, 0)
#   rbx : line (i-1, j)      rbp : line (i+1, j)
#   r12 : line (i, j-1)      r13 : line (i, j+1)
#   r14 : destination line base (i, j, 0)
#   ymm15 : 0.125 broadcast

    .section .rodata
    .align 8
.Leighth:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # r15 = 8 * n * n
    movq  %rsi, %r15
    imulq %r15, %r15
    shlq  $3, %r15

    # rdi = 2 * tsteps (two half-steps per time step)
    addq  %rdi, %rdi

    # rsi = n-1 (loop bound for i, j, k)
    subq  $1, %rsi

    # r11 = 1 + ((n-2) & -4)
    movq  %rsi, %r10
    subq  $1, %r10
    andq  $-4, %r10
    leaq  1(%r10), %r11

    # ymm15 = 0.125 broadcast
    vbroadcastsd .Leighth(%rip), %ymm15

.Lhalf:
    movq  $1, %r8
.Li_loop:
    cmpq  %rsi, %r8               # i < n-1 ?
    jae   .Li_done

    movq  $1, %r9
.Lj_loop:
    cmpq  %rsi, %r9               # j < n-1 ?
    jae   .Lj_done

    # --- compute line pointers for (i, j) ---
    movq  %r15, %rax
    imulq %r8, %rax               # 8*n*n * i

    leaq  (%rcx,%rax), %r14
    leaq  8(%r14,%r9,8), %r14     # dst line (i, j, 0)

    leaq  (%rdx,%rax), %rbx
    leaq  8(%rbx,%r9,8), %rbx     # src line (i, j, 0) = base

    leaq  (%rbx,%r15), %rbp       # line (i+1, j)
    movq  %rbx, %rax              # base
    subq  %r15, %rbx              # line (i-1, j)

    leaq  8(%rax,%rsi,8), %r13    # line (i, j+1) = base + 8*n
    leaq  (%rax,%rax), %r12
    subq  %r13, %r12              # line (i, j-1) = base - 8*n

    # --- vectorized k loop: k = 1, 5, 9, ... while k < r11 ---
    movq  $1, %r10
.Lkvec:
    cmpq  %r11, %r10
    jae   .Lkvec_done

    vmovupd (%rax,%r10,8), %ymm0      # c
    vaddpd  %ymm0, %ymm0, %ymm3       # 2c
    vmovupd (%rbp,%r10,8), %ymm4      # A_{i+1,j,k}
    vsubpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rbx,%r10,8), %ymm4, %ymm4   # d_i
    vmovupd (%r13,%r10,8), %ymm1      # A_{i,j+1,k}
    vsubpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%r12,%r10,8), %ymm1, %ymm1   # d_j
    vaddpd  %ymm1, %ymm4, %ymm4       # d_i + d_j
    vmovupd 8(%rax,%r10,8), %ymm2     # A_{i,j,k+1}
    vsubpd  %ymm3, %ymm2, %ymm2
    vaddpd  -8(%rax,%r10,8), %ymm2, %ymm2 # d_k
    vaddpd  %ymm2, %ymm4, %ymm4       # (d_i + d_j) + d_k
    vmulpd  %ymm15, %ymm4, %ymm4      # 0.125 * sum
    vaddpd  %ymm0, %ymm4, %ymm4       # c + 0.125 * sum
    vmovupd %ymm4, (%r14,%r10,8)

    addq  $4, %r10
    jmp   .Lkvec
.Lkvec_done:

    # --- scalar k loop: remaining k while k < n-1 ---
.Lksc:
    cmpq  %rsi, %r10
    jae   .Lksc_done

    vmovsd  (%rax,%r10,8), %xmm0      # c
    vaddsd  %xmm0, %xmm0, %xmm3       # 2c
    vmovsd  (%rbp,%r10,8), %xmm4      # A_{i+1,j,k}
    vsubsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rbx,%r10,8), %xmm4, %xmm4   # d_i
    vmovsd  (%r13,%r10,8), %xmm1      # A_{i,j+1,k}
    vsubsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%r12,%r10,8), %xmm1, %xmm1   # d_j
    vaddsd  %xmm1, %xmm4, %xmm4       # d_i + d_j
    vmovsd  8(%rax,%r10,8), %xmm2     # A_{i,j,k+1}
    vsubsd  %xmm3, %xmm2, %xmm2
    vaddsd  -8(%rax,%r10,8), %xmm2, %xmm2 # d_k
    vaddsd  %xmm2, %xmm4, %xmm4       # (d_i + d_j) + d_k
    vmulsd  %xmm15, %xmm4, %xmm4      # 0.125 * sum
    vaddsd  %xmm0, %xmm4, %xmm4       # c + 0.125 * sum
    vmovsd  %xmm4, (%r14,%r10,8)

    incq  %r10
    jmp   .Lksc
.Lksc_done:

    incq  %r9
    jmp   .Lj_loop
.Lj_done:
    incq  %r8
    jmp   .Li_loop
.Li_done:

    # next half-step: swap source and destination
    xchgq %rdx, %rcx
    decq  %rdi
    jnz   .Lhalf

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    vzeroupper
    ret

    .size heat3d, .-heat3d
