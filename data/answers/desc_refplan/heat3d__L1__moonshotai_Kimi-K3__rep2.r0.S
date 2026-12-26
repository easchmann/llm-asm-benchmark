# heat3d: 3D heat equation stencil, 7-point, coefficient 1/8.
# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Implementation notes (fix relative to the plan): the plan allocated all 16
# GPRs but never accounted for a register holding 8*n (needed to form the
# j-1 / j+1 line pointers).  The k loops therefore use iteration counters
# instead of the planned end index r11 = 1 + ((n-2) & -4), which frees r10
# and r11; r11 then holds 8*n permanently.  Everything else follows the plan.

    .text
    .globl heat3d
    .type  heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    addq    %rdi, %rdi              # rdi = 2*tsteps half-steps
    leaq    (,%rsi,8), %r11         # r11 = 8*n      (j stride in bytes)
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15                # r15 = 8*n*n    (i stride in bytes)
    vbroadcastsd .LC0125(%rip), %ymm15   # ymm15 = 0.125 in all lanes

.Lhalf_step:
    movq    $1, %r8                 # i = 1
.Li_loop:
    movq    $1, %r9                 # j = 1
.Lj_loop:
    # ---- set up the six line pointers for (i, j), k = 1 ----
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax               # rax = i*n + j
    imulq   %rsi, %rax              # rax = (i*n + j)*n
    leaq    (%rcx,%rax,8), %r14     # r14 = dst  + 8*(i*n+j)*n
    leaq    (%rdx,%rax,8), %rax     # rax = src  + 8*(i*n+j)*n
    addq    $8, %rax                # centre line,      k = 1
    addq    $8, %r14                # dest line,        k = 1
    movq    %rax, %rbx
    subq    %r15, %rbx              # i-1 line, k = 1
    leaq    (%rax,%r15), %rbp       # i+1 line, k = 1
    movq    %rax, %r12
    subq    %r11, %r12              # j-1 line, k = 1
    leaq    (%rax,%r11), %r13       # j+1 line, k = 1

    # ---- vector part over k: 4 points per iteration ----
    leaq    -2(%rsi), %r10
    shrq    $2, %r10                # r10 = (n-2)/4 vector iterations
    testq   %r10, %r10
    jz      .Lscalar_part
.Lk_vec:
    vmovupd (%rax), %ymm0           # c
    vaddpd  %ymm0, %ymm0, %ymm7     # 2*c
    vmovupd (%rbp), %ymm1
    vsubpd  %ymm7, %ymm1, %ymm1
    vaddpd  (%rbx), %ymm1, %ymm1    # d_i = A[i+1] - 2c + A[i-1]
    vmovupd (%r13), %ymm2
    vsubpd  %ymm7, %ymm2, %ymm2
    vaddpd  (%r12), %ymm2, %ymm2    # d_j = A[j+1] - 2c + A[j-1]
    vmovupd 8(%rax), %ymm3
    vsubpd  %ymm7, %ymm3, %ymm3
    vaddpd  -8(%rax), %ymm3, %ymm3  # d_k = A[k+1] - 2c + A[k-1]
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0     # c + 0.125*d_i
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     #   + 0.125*d_j
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0     #   + 0.125*d_k
    vmovupd %ymm0, (%r14)
    addq    $32, %rax
    addq    $32, %rbx
    addq    $32, %rbp
    addq    $32, %r12
    addq    $32, %r13
    addq    $32, %r14
    decq    %r10
    jnz     .Lk_vec

.Lscalar_part:
    # ---- scalar part over k: remaining (n-2)&3 points ----
    leaq    -2(%rsi), %r10
    andq    $3, %r10                # r10 = (n-2) mod 4 scalar iterations
    testq   %r10, %r10
    jz      .Lk_done
.Lk_scalar:
    vmovsd  (%rax), %xmm0           # c
    vaddsd  %xmm0, %xmm0, %xmm7     # 2*c
    vmovsd  (%rbp), %xmm1
    vsubsd  %xmm7, %xmm1, %xmm1
    vaddsd  (%rbx), %xmm1, %xmm1    # d_i
    vmovsd  (%r13), %xmm2
    vsubsd  %xmm7, %xmm2, %xmm2
    vaddsd  (%r12), %xmm2, %xmm2    # d_j
    vmovsd  8(%rax), %xmm3
    vsubsd  %xmm7, %xmm3, %xmm3
    vaddsd  -8(%rax), %xmm3, %xmm3  # d_k
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14)
    addq    $8, %rax
    addq    $8, %rbx
    addq    $8, %rbp
    addq    $8, %r12
    addq    $8, %r13
    addq    $8, %r14
    decq    %r10
    jnz     .Lk_scalar
.Lk_done:
    incq    %r9                     # j++
    leaq    -1(%rsi), %rax          # rax = n-1 (scratch; pointers
    cmpq    %rax, %r9               #   recomputed next iteration)
    jl      .Lj_loop                # loop while j < n-1
    incq    %r8                     # i++
    cmpq    %rax, %r8
    jl      .Li_loop                # loop while i < n-1

    # ---- half-step finished: swap src and dst ----
    xchgq   %rdx, %rcx
    subq    $1, %rdi
    jnz     .Lhalf_step

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   heat3d, .-heat3d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC0125:
    .double 0.125
