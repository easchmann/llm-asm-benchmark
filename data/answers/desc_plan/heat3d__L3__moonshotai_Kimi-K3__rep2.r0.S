    .text
    .globl heat3d
    .type  heat3d, @function
# void heat3d(long tsteps /*rdi*/, long n /*rsi*/, double *A /*rdx*/, double *B /*rcx*/)
heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

# ---- derived constants ------------------------------------------------
    leaq  (, %rsi, 8), %r8      # r8  = 8*n     j-stride (bytes)
    movq  %rsi, %rax
    imulq %rsi, %rax
    leaq  (, %rax, 8), %r9      # r9  = 8*n*n   i-stride (bytes)
    leaq  -2(%rsi), %r10        # r10 = m = n-2 interior extent per axis
    leaq  (%rdi, %rdi), %r11    # r11 = 2*tsteps passes (A->B, B->A, ...)

    testq %r11, %r11            # safety guard (contract: tsteps >= 1)
    jle   .Ldone
    testq %r10, %r10            # safety guard (contract: n >= 3)
    jle   .Ldone

    movq  %rdx, %r14            # r14 = current source base (A first)
    movq  %rcx, %r15            # r15 = current dest   base (B first)
    movq  %r8, %rdi
    negq  %rdi                  # rdi = -j-stride
    movq  %r9, %rsi
    negq  %rsi                  # rsi = -i-stride

    vbroadcastsd .Lc0125(%rip), %ymm14   # 0.125 in all 4 lanes
    vbroadcastsd .Lc025(%rip),  %ymm15   # 0.25  in all 4 lanes

# =========================================================================
# One pass: dst(i,j,k) = 0.125*(sum of 6 neighbours of src) + 0.25*src(i,j,k)
# (algebraically: src + 0.125 * sum of the three second differences)
# =========================================================================
.Lpass:
    leaq  (%r14, %r8), %r12     # source cursor -> element (1,1,1)
    addq  %r9, %r12
    addq  $8, %r12
    leaq  (%r15, %r8), %r13     # destination cursor -> element (1,1,1)
    addq  %r9, %r13
    addq  $8, %r13

    movq  %r10, %rbx            # i trip count  (1 .. n-2)
.Li:
    movq  %r10, %rbp            # j trip count  (1 .. n-2)
.Lj:
    movq  %r10, %rax            # k elements remaining in this row

# ---- vector loop: 4 doubles per iteration ------------------------------
.Lvloop:
    cmpq  $4, %rax
    jl    .Lsloop
    vmovupd (%r12), %ymm0           # center
    vmovupd -8(%r12), %ymm1         # k-1
    vmovupd 8(%r12), %ymm2          # k+1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd (%r12, %rdi), %ymm2     # j-1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd (%r12, %r8), %ymm2      # j+1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd (%r12, %rsi), %ymm2     # i-1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd (%r12, %r9), %ymm2      # i+1
    vaddpd  %ymm2, %ymm1, %ymm1     # sum of 6 neighbours
    vmulpd  %ymm14, %ymm1, %ymm1    # * 0.125
    vmulpd  %ymm15, %ymm0, %ymm0    # center * 0.25
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13)
    addq  $32, %r12
    addq  $32, %r13
    subq  $4, %rax
    jmp   .Lvloop

# ---- scalar tail (0-3 elements; whole row when m < 4) -------------------
.Lsloop:
    testq %rax, %rax
    jz    .Lrowend
    vmovsd (%r12), %xmm0
    vmovsd -8(%r12), %xmm1
    vmovsd 8(%r12), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd (%r12, %rdi), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd (%r12, %r8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd (%r12, %rsi), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd (%r12, %r9), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1    # * 0.125 (low lane)
    vmulsd  %xmm15, %xmm0, %xmm0    # * 0.25
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13)
    addq  $8, %r12
    addq  $8, %r13
    subq  $1, %rax
    jmp   .Lsloop

# ---- end of row: cursor sits at k = n-1, skip 2 elements to (i, j+1, 1)
.Lrowend:
    addq  $16, %r12
    addq  $16, %r13
    subq  $1, %rbp
    jnz   .Lj

# ---- end of j loop: cursor at (i, n-1, 1), advance 2 rows -> (i+1, 1, 1)
    leaq  (%r8, %r8), %rax
    addq  %rax, %r12
    addq  %rax, %r13
    subq  $1, %rbx
    jnz   .Li

# ---- end of pass: swap source and destination bases ---------------------
    movq  %r14, %rax
    movq  %r15, %r14
    movq  %rax, %r15
    subq  $1, %r11
    jnz   .Lpass

.Ldone:
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
.Lc025:
    .double 0.25
