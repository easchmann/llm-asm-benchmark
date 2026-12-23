# mm2: D = alpha*A*B*C + beta*D
# tmp (ni x nj) receives alpha*A*B as intermediate.
# A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, all row-major doubles.

    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp                  # local slot: save ni; keeps stack aligned

    # Stack layout here: (%rsp)=ni slot, 56(%rsp)=ret, 64(%rsp)=B, 72(%rsp)=C, 80(%rsp)=D
    movq  %rdi, (%rsp)              # save ni
    movq  80(%rsp), %rbx            # rbx = D
    movq  64(%rsp), %r14            # r14 = B
    movq  72(%rsp), %r15            # r15 = C
    movq  %r8,  %r12                # r12 = tmp
    movq  %r9,  %r13                # r13 = A
    movq  %rdi, %rbp                # rbp = ni (row counter, phase A)
    movq  %rsi, %r9                 # r9  = nj
    movq  %rdx, %rdi                # rdi = nk
    movq  %rcx, %r11                # r11 = nl

    vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1       # ymm1 = beta
    vxorps      %ymm3, %ymm3, %ymm3 # ymm3 = 0

# ================= Phase 1: tmp = alpha * A*B =================
.LrowA:
        # zero tmp row (nj doubles)
    movq  %r9, %rdx
    shrq  $2, %rdx                  # full 4-blocks
    movq  %r9, %r10
    andq  $3, %r10                  # scalar tail
    movq  %r12, %rax
    testq %rdx, %rdx
    je    .Lzt1
.Lzv1:
    vmovupd %ymm3, (%rax)
    addq  $32, %rax
    decq  %rdx
    jnz   .Lzv1
.Lzt1:
    testq %r10, %r10
    je    .Lzd1
.Lzs1:
    vmovsd %xmm3, (%rax)
    addq  $8, %rax
    decq  %r10
    jnz   .Lzs1
.Lzd1:

        # k loop: tmp[i][j] += A[i][k] * B[k][j]
    xorq  %rcx, %rcx                # k = 0
    movq  %rdi, %rsi                # nk iterations
.Lk1:
    vbroadcastsd (%r13,%rcx,8), %ymm5        # a = A[i][k] (xmm5 = a)
    movq  %rcx, %r8
    imul  %r9, %r8
    leaq  (%r14,%r8,8), %r8                  # r8 = &B[k][0]
    movq  %r9, %rdx
    shrq  $2, %rdx
    movq  %r9, %r10
    andq  $3, %r10
    movq  %r12, %rax                         # rax = &tmp[i][0]
    testq %rdx, %rdx
    je    .Lkt1
.Lkv1:
    vmovupd (%rax), %ymm2
    vmovupd (%r8),  %ymm4
    vmulpd  %ymm5,  %ymm4, %ymm4
    vaddpd  %ymm4,  %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq  $32, %rax
    addq  $32, %r8
    decq  %rdx
    jnz   .Lkv1
.Lkt1:
    testq %r10, %r10
    je    .Lkd1
.Lks1:
    vmovsd (%rax), %xmm2
    vmovsd (%r8),  %xmm4
    vmulsd %xmm5,  %xmm4, %xmm4
    vaddsd %xmm4,  %xmm2, %xmm2
    vmovsd %xmm2, (%rax)
    addq  $8, %rax
    addq  $8, %r8
    decq  %r10
    jnz   .Lks1
.Lkd1:
    incq  %rcx
    decq  %rsi
    jnz   .Lk1

        # tmp row *= alpha
    movq  %r12, %rax
    movq  %r9, %rdx
    shrq  $2, %rdx
    movq  %r9, %r10
    andq  $3, %r10
    testq %rdx, %rdx
    je    .Lat1
.Lav1:
    vmovupd (%rax), %ymm2
    vmulpd  %ymm0,  %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq  $32, %rax
    decq  %rdx
    jnz   .Lav1
.Lat1:
    testq %r10, %r10
    je    .Lad1
.Las1:
    vmovsd (%rax), %xmm2
    vmulsd %xmm0,  %xmm2, %xmm2
    vmovsd %xmm2, (%rax)
    addq  $8, %rax
    decq  %r10
    jnz   .Las1
.Lad1:

    leaq  (%r12,%r9,8), %r12        # next tmp row
    leaq  (%r13,%rdi,8), %r13       # next A row
    decq  %rbp
    jnz   .LrowA

# ================= Phase 2: D = tmp*C + beta*D =================
    movq  (%rsp), %rbp              # rbp = ni (row counter, phase B)
.LrowB:
    movq  %r12, %rax                # rax = &tmp[i][0]
    xorq  %rcx, %rcx                # j = 0
    movq  %r9, %rsi                 # nj iterations
.Lj2:
    vbroadcastsd (%rax), %ymm5               # t = tmp[i][j] (xmm5 = t)
    movq  %rcx, %r10
    imul  %r11, %r10
    leaq  (%r15,%r10,8), %r10                # r10 = &C[j][0]
    movq  %rbx, %r8                          # r8 = &D[i][0]
    movq  %r11, %rdx
    shrq  $2, %rdx                           # full blocks of nl
    movq  %r11, %rdi
    andq  $3, %rdi                           # scalar tail of nl
    testq %rdx, %rdx
    je    .Llt2
.Llv2:
    vmovupd (%r8),  %ymm2
    vmulpd  %ymm1,  %ymm2, %ymm2             # beta * D[i][l..l+3]
    vmovupd (%r10), %ymm4
    vmulpd  %ymm5,  %ymm4, %ymm4             # t * C[j][l..l+3]
    vaddpd  %ymm4,  %ymm2, %ymm2
    vmovupd %ymm2, (%r8)
    addq  $32, %r8
    addq  $32, %r10
    decq  %rdx
    jnz   .Llv2
.Llt2:
    testq %rdi, %rdi
    je    .Lld2
.Lls2:
    vmovsd (%r8),  %xmm2
    vmulsd %xmm1,  %xmm2, %xmm2              # beta * D[i][l]
    vmovsd (%r10), %xmm4
    vmulsd %xmm5,  %xmm4, %xmm4              # t * C[j][l]
    vaddsd %xmm4,  %xmm2, %xmm2
    vmovsd %xmm2, (%r8)
    addq  $8, %r8
    addq  $8, %r10
    decq  %rdi
    jnz   .Lls2
.Lld2:
    addq  $8, %rax                           # next tmp element
    incq  %rcx
    decq  %rsi
    jnz   .Lj2

    leaq  (%rbx,%r11,8), %rbx        # next D row
    leaq  (%r12,%r9,8), %r12         # next tmp row
    decq  %rbp
    jnz   .LrowB

    vzeroupper
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size mm2, .-mm2
