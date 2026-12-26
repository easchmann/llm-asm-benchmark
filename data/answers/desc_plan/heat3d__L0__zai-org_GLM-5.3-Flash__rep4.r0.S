# heat3d - 3D heat equation stencil (PolyBench-style), 2 sweeps per time step.
# GNU assembler, AT&T syntax, System V x86-64, Linux.
# Uses AVX (256-bit) for the inner k loop and VEX-encoded scalar ops for the tail.

    .text
    .globl heat3d
    .type  heat3d, @function

# ------------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Register usage:
#   r10 = remaining time steps
#   rbx = j stride (8*n bytes)
#   rbp = i stride (8*n*n bytes)
#   r12 = current source pointer  (A first, then B, then A, ...)
#   r13 = current destination pointer
#   r14 = i loop counter
#   r15 = m = n-2 (number of interior elements per dimension)
#   rdi = -rbp, rsi = -rbx (negated strides, for lea-based neighbor addrs)
#   r11 = phase counter (2 phases per time step)
#   rax = j loop counter
#   r8  = pointer to current source element (i,j,k)
#   r9  = pointer to current destination element (i,j,k)
#   rcx = vector group counter (then lea temp in tail)
#   rdx = lea temp / scalar tail counter
#   ymm14 = broadcast 0.125, ymm15 = broadcast 2.0
#
# Note: the plan's addressing form [r8+rax-rbx] is not encodable (x86
# allows only base+index*scale+disp), so the row pointers r8/r9 walk
# element-by-element and the i/j neighbors are formed with lea temps
# using the (negated) stride registers.
# ------------------------------------------------------------------

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r10            # tsteps
    movq  %rdx, %r12            # src = A
    movq  %rcx, %r13            # dst = B
    movq  %rsi, %r15
    subq  $2, %r15              # m = n - 2  (>= 1 for n >= 3)
    movq  %rsi, %r14
    shlq  $3, %r14              # 8n
    movq  %r14, %rbx            # j stride = 8n
    imulq %rsi, %r14            # 8*n*n
    movq  %r14, %rbp            # i stride = 8*n*n
    movq  %rbx, %rsi
    negq  %rsi                  # -8n
    movq  %rbp, %rdi
    negq  %rdi                  # -8*n*n

    vbroadcastsd .Ltwo(%rip), %ymm15    # 2.0
    vbroadcastsd .Lo125(%rip), %ymm14   # 0.125

.Ltime_loop:
    movl  $2, %r11d             # two phases per time step

.Lphase_loop:
    # r8 = &src(1,1,1), r9 = &dst(1,1,1)
    leaq  (%r12,%rbp), %r8
    leaq  (%r13,%rbp), %r9
    addq  %rbx, %r8
    addq  %rbx, %r9
    addq  $8, %r8
    addq  $8, %r9

    movq  %r15, %r14            # i counter = m

.Li_loop:
    movq  %r15, %rax            # j counter = m

.Lj_loop:
    movq  %r15, %rcx
    shrq  $2, %rcx              # number of full 4-element vector groups
    testq %rcx, %rcx
    jz    .Ltail

.Lv_loop:
    # --- load the seven input vectors for lanes k..k+3 ---
    leaq  (%r8,%rbp), %rdx
    vmovupd (%rdx), %ymm0       # A[i+1][j][k..k+3]
    leaq  (%r8,%rdi), %rdx
    vmovupd (%rdx), %ymm1       # A[i-1][j][k..k+3]
    leaq  (%r8,%rbx), %rdx
    vmovupd (%rdx), %ymm2       # A[i][j+1][k..k+3]
    leaq  (%r8,%rsi), %rdx
    vmovupd (%rdx), %ymm3       # A[i][j-1][k..k+3]
    vmovupd (%r8), %ymm4        # c = A[i][j][k..k+3]
    vmovupd 8(%r8), %ymm5       # A[i][j][k+1..k+4]
    vmovupd -8(%r8), %ymm6      # A[i][j][k-1..k+2]

    # --- exactly reproduce the C expression, no FMA, per-term 0.125 ---
    vmulpd %ymm15, %ymm4, %ymm7 # 2c (exact power-of-two scale)
    vsubpd %ymm7, %ymm0, %ymm0
    vaddpd %ymm1, %ymm0, %ymm0  # D1 = (A[i+1] - 2c) + A[i-1]
    vsubpd %ymm7, %ymm2, %ymm2
    vaddpd %ymm3, %ymm2, %ymm2  # D2 = (A[j+1] - 2c) + A[j-1]
    vsubpd %ymm7, %ymm5, %ymm5
    vaddpd %ymm6, %ymm5, %ymm5  # D3 = (A[k+1] - 2c) + A[k-1]
    vmulpd %ymm14, %ymm0, %ymm0 # 0.125*D1
    vmulpd %ymm14, %ymm2, %ymm2 # 0.125*D2
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm14, %ymm5, %ymm5 # 0.125*D3
    vaddpd %ymm5, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0  # + c
    vmovupd %ymm0, (%r9)        # B[i][j][k..k+3]

    addq  $32, %r8
    addq  $32, %r9
    decq  %rcx
    jnz   .Lv_loop

.Ltail:
    movq  %r15, %rdx
    andq  $3, %rdx              # remaining interior elements (m mod 4)
    jz    .Ltail_done

.Ltail_loop:
    vmovsd (%r8), %xmm0         # c
    vaddsd %xmm0, %xmm0, %xmm1  # 2c (exact)
    leaq  (%r8,%rbp), %rcx
    vmovsd (%rcx), %xmm2        # i+1
    leaq  (%r8,%rdi), %rcx
    vmovsd (%rcx), %xmm3        # i-1
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm3, %xmm2, %xmm2  # D1
    leaq  (%r8,%rbx), %rcx
    vmovsd (%rcx), %xmm4        # j+1
    leaq  (%r8,%rsi), %rcx
    vmovsd (%rcx), %xmm5        # j-1
    vsubsd %xmm1, %xmm4, %xmm4
    vaddsd %xmm5, %xmm4, %xmm4  # D2
    vmovsd 8(%r8), %xmm5        # k+1
    vmovsd -8(%r8), %xmm6       # k-1
    vsubsd %xmm1, %xmm5, %xmm5
    vaddsd %xmm6, %xmm5, %xmm5  # D3
    vmulsd %xmm14, %xmm2, %xmm2 # 0.125*D1
    vmulsd %xmm14, %xmm4, %xmm4 # 0.125*D2
    vaddsd %xmm4, %xmm2, %xmm2
    vmulsd %xmm14, %xmm5, %xmm5 # 0.125*D3
    vaddsd %xmm5, %xmm2, %xmm2
    vaddsd %xmm0, %xmm2, %xmm2  # + c
    vmovsd %xmm2, (%r9)

    addq  $8, %r8
    addq  $8, %r9
    decq  %rdx
    jnz   .Ltail_loop

.Ltail_done:
    # advance row pointer from (i,j,*) to (i,j+1,*): net walk is 8m, +16 => 8n
    addq  $16, %r8
    addq  $16, %r9
    decq  %rax
    jnz   .Lj_loop

    # after m rows r8/r9 = &(i, n-1, 1); next is &(i+1, 1, 1): + rbp - (n-2)*rbx
    # = rbp - (8n*n - 16n) = +2*rbx (since rbp = 8n*n)
    addq  %rbx, %r8
    addq  %rbx, %r8
    addq  %rbx, %r9
    addq  %rbx, %r9
    decq  %r14
    jnz   .Li_loop

.Lphase_done:
    # swap source and destination for the next phase
    movq  %r12, %rax
    movq  %r13, %r12
    movq  %rax, %r13
    decq  %r11
    jnz   .Lphase_loop

    decq  %r10
    jnz   .Ltime_loop

    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 16
.Ltwo:
    .double 2.0
.Lo125:
    .double 0.125
