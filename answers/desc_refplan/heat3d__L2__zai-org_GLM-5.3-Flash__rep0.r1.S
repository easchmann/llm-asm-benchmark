# void heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 SysV. Uses AVX (256-bit), no AVX-512.
#
# Each time step = two half-steps (A->B, then B->A), swapping rdx/rcx.
#
# Register map:
#   rdi : remaining half-steps (2 * tsteps)
#   rdx : source array base (swapped with rcx after every half-step)
#   rcx : destination array base
#   rsi : 8*n   (stride of one j-line in bytes)
#   r15 : 8*n*n (stride of one i-plane in bytes)
#   (%rsp) : n-1 (loop bound for i, j, k)
#   r8  : i, r9 : j, r10 : k
#   r11 : end of the vectorized k range = 1 + ((n-2) & -4)
#   rax : source line (i, j, 0)
#   r14 : destination line (i, j, 0)
#   rbx : line (i-1, j)   rbp : line (i+1, j)
#   r12 : line (i, j-1)   r13 : line (i, j+1)
#   ymm15 : 0.125 broadcast
#
# Line byte offset of (i, j, 0) is (i*n + j)*n*8 = i*8n^2 + j*8n.

    .section .rodata
    .align 32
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
    subq  $16, %rsp

    # r15 = 8 * n * n
    movq  %rsi, %rax
    imulq %rsi, %rax
    shlq  $3, %rax
    movq  %rax, %r15

    # rax = 8 * n ; rsi = 8 * n
    movq  %rsi, %rax
    shlq  $3, %rax
    movq  %rax, %rsi

    # (%rsp) = n - 1
    shrq  $3, %rax
    subq  $1, %rax
    movq  %rax, (%rsp)

    # r11 = 1 + ((n-2) & -4)  (end of vectorized k range)
    subq  $1, %rax
    andq  $-4, %rax
    leaq  1(%rax), %r11

    # rdi = 2 * tsteps (two half-steps per time step)
    addq  %rdi, %rdi

    # ymm15 = 0.125 broadcast
    vbroadcastsd .Leighth(%rip), %ymm15

.Lhalf:
    movq  $1, %r8
.Li_loop:
    cmpq  (%rsp), %r8             # i < n-1 ?
    jae   .Li_done

    movq  $1, %r9
.Lj_loop:
    cmpq  (%rsp), %r9             # j < n-1 ?
    jae   .Lj_done

    # --- compute line pointers for (i, j) ---
    movq  %r8, %rax
    imulq %r15, %rax              # i * (8*n*n)
    movq  %r9, %rbp
    imulq %rsi, %rbp              # j * (8*n)
    addq  %rbp, %rax              # line byte offset (i*n + j)*n*8

    leaq  (%rdx,%rax), %rbp       # src line (i, j, 0)
    leaq  (%rcx,%rax), %r14       # dst line (i, j, 0)
    movq  %rbp, %rax              # rax = src line (i, j, 0)

    leaq  (%rax,%r15), %rbp       # line (i+1, j)
    movq  %rax, %rbx
    subq  %r15, %rbx              # line (i-1, j)
    leaq  (%rax,%rsi), %r13       # line (i, j+1)
    movq  %rax, %r12
    subq  %rsi, %r12              # line (i, j-1)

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
    cmpq  (%rsp), %r10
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

    addq  $16, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    vzeroupper
    ret

    .size heat3d, .-heat3d
