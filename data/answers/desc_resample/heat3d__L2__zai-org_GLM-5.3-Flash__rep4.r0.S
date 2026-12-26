# heat3d - 3-D heat equation stencil (two half-steps per time step)
# void heat3d(long tsteps, long n, double *A, double *B)
# RDI = tsteps, RSI = n, RDX = A, RCX = B
# Element (i,j,k) is at index (i*n + j)*n + k.  Only 1 <= i,j,k <= n-2 written.

    .text
    .globl  heat3d
    .type   heat3d, @function

    .section .rodata
    .align 16
.LC_two:                 # 2.0 broadcast constant
    .double 2.0
.LC_eighth:              # 0.125 broadcast constant
    .double 0.125

    .text
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $32, %rsp

    movq  %rdi, %r12            # r12 = tsteps (loop counter)
    movq  %rsi, %r13            # r13 = n
    movq  %rdx, %r14            # r14 = source array (A first)
    movq  %rcx, %r15            # r15 = destination array (B first)

    movq  %rsi, %rbp
    imulq %rsi, %rbp            # rbp = n*n

    leaq  -2(%rsi), %rax        # rax = n-2  (number of interior k values)
    movq  %rax, %rcx
    shrq  $2, %rcx              # full 4-wide vector blocks
    movq  %rcx, (%rsp)          # [rsp]     = m = (n-2)/4
    andq  $3, %rax              # scalar remainder
    movq  %rax, 8(%rsp)         # [rsp+8]   = s = (n-2)%4

    vbroadcastsd .LC_two(%rip), %ymm15
    vbroadcastsd .LC_eighth(%rip), %ymm14

.Lstep:
    movq  $1, %rbx              # rbx = i, runs 1 .. n-2
.Li_loop:
    movq  $1, %rdx              # rdx = j, runs 1 .. n-2
.Lj_loop:
    # ---- base pointers for fixed (i,j) ----
    # rax = &src[(i*n+j)*n], rdi = &dst[(i*n+j)*n]
    movq  %rbx, %rax
    imulq %rbp, %rax            # i * n*n
    addq  %rdx, %rax            # i*n*n + j
    imulq %r13, %rax            # (i*n*n + j) * n  = (i*n + j)*n
    shlq  $3, %rax
    addq  %r14, %rax            # center row of source

    movq  %rbx, %rdi
    imulq %rbp, %rdi
    addq  %rdx, %rdi
    imulq %r13, %rdi
    shlq  $3, %rdi
    addq  %r15, %rdi            # center row of destination

    movq  %rbp, %rcx
    shlq  $3, %rcx              # n*n * 8
    movq  %rax, %r8
    addq  %rcx, %r8             # r8 = row (i+1)   -> D_i plus neighbor
    movq  %rax, %r9
    subq  %rcx, %r9             # r9 = row (i-1)   -> D_i minus neighbor
    movq  %r13, %rcx
    shlq  $3, %rcx              # n * 8
    movq  %rax, %r10
    addq  %rcx, %r10            # r10 = column (j+1) -> D_j plus neighbor
    movq  %rax, %r11
    subq  %rcx, %r11            # r11 = column (j-1) -> D_j minus neighbor

    movq  $8, %rsi              # rsi = byte offset of k = 1
    movq  (%rsp), %rcx          # rcx = number of 4-wide blocks
    testq %rcx, %rcx
    jz    .Ltail

    # ---- vectorized k loop: 4 doubles per iteration ----
    # B = A + 0.125*((Ai+ - 2A + Ai-) + (Aj+ - 2A + Aj-) + (Ak+ - 2A + Ak-))
.Lv_loop:
    vmovupd (%rax,%rsi),  %ymm0     # A(k)          center
    vmovupd -8(%rax,%rsi), %ymm1    # A(k-1)
    vmovupd 8(%rax,%rsi),  %ymm2    # A(k+1)
    vmovupd (%r8,%rsi),   %ymm3     # A(i+1,j,k)
    vmovupd (%r9,%rsi),   %ymm4     # A(i-1,j,k)
    vmovupd (%r10,%rsi),  %ymm5     # A(i,j+1,k)
    vmovupd (%r11,%rsi),  %ymm6     # A(i,j-1,k)

    vmulpd  %ymm15, %ymm0, %ymm8    # 2*C (exact: scale by 2)

    # D_i
    vsubpd  %ymm8, %ymm3, %ymm9     # A(i+1) - 2C
    vaddpd  %ymm4, %ymm9, %ymm9     # + A(i-1)
    vmulpd  %ymm14, %ymm9, %ymm9    # * 0.125
    vmovapd %ymm9, %ymm7

    # D_j
    vsubpd  %ymm8, %ymm5, %ymm3
    vaddpd  %ymm6, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm7, %ymm7

    # D_k
    vsubpd  %ymm8, %ymm2, %ymm4
    vaddpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm14, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm7, %ymm7

    vaddpd  %ymm0, %ymm7, %ymm7     # + A(i,j,k)
    vmovupd %ymm7, (%rdi,%rsi)

    addq  $32, %rsi
    decq  %rcx
    jnz   .Lv_loop

.Ltail:
    movq  8(%rsp), %rcx             # scalar remainder count
    testq %rcx, %rcx
    jz    .Lnextj

.Ls_loop:
    vmovsd (%rax,%rsi),   %xmm0
    vmovsd -8(%rax,%rsi), %xmm1
    vmovsd 8(%rax,%rsi),  %xmm2
    vmovsd (%r8,%rsi),    %xmm3
    vmovsd (%r9,%rsi),    %xmm4
    vmovsd (%r10,%rsi),   %xmm5
    vmovsd (%r11,%rsi),   %xmm6

    vmulpd  %xmm15, %xmm0, %xmm8
    vsubpd  %xmm8, %xmm3, %xmm9
    vaddpd  %xmm4, %xmm9, %xmm9
    vmulpd  %xmm14, %xmm9, %xmm9
    vmovapd %xmm9, %xmm7
    vsubpd  %xmm8, %xmm5, %xmm3
    vaddpd  %xmm6, %xmm3, %xmm3
    vmulpd  %xmm14, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm7, %xmm7
    vsubpd  %xmm8, %xmm2, %xmm4
    vaddpd  %xmm1, %xmm4, %xmm4
    vmulpd  %xmm14, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm7, %xmm7
    vaddpd  %xmm0, %xmm7, %xmm7
    vmovsd  %xmm7, (%rdi,%rsi)

    addq  $8, %rsi
    decq  %rcx
    jnz   .Ls_loop

.Lnextj:
    incq  %rdx
    leaq  -1(%r13), %rax            # continue while j < n-1
    cmpq  %rax, %rdx
    jb    .Lj_loop

    incq  %rbx
    leaq  -1(%r13), %rax            # continue while i < n-1
    cmpq  %rax, %rbx
    jb    .Li_loop

    # swap roles: second half-step applies the same stencil from B back into A
    movq  %r14, %rax
    movq  %r15, %r14
    movq  %rax, %r15

    decq  %r12
    jnz   .Lstep

    vzeroupper
    addq  $32, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size heat3d, .-heat3d
