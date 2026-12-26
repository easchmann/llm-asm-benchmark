.text
.globl syrk
syrk:
    // Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Move arguments to callee-saved registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # m
    movq %rdx, %r14          # C
    movq %rcx, %r15          # A

    // Store alpha, beta in xmm12, xmm13
    vmovapd %xmm0, %xmm12    # alpha
    vmovapd %xmm1, %xmm13    # beta

    xorq %rbx, %rbx          # i = 0
.Louter:
    cmpq %r12, %rbx
    jge .Ldone

    // C_i = C + i*n
    movq %r12, %rax
    imulq %rbx, %rax
    leaq (%r14,%rax,8), %r8  # r8 = C_i

    // A_i = A + i*m
    movq %r13, %rax
    imulq %rbx, %rax
    leaq (%r15,%rax,8), %r9  # r9 = A_i

    xorq %rcx, %rcx          # j = 0
.Linner:
    cmpq %rbx, %rcx
    ja .Lnext_i              # if j > i, break

    // A_j = A + j*m
    movq %r13, %rax
    imulq %rcx, %rax
    leaq (%r15,%rax,8), %r10 # r10 = A_j

    // compute dot product A_i · A_j
    // vector accumulator: ymm3, scalar accumulator: xmm2
    vxorpd %ymm3, %ymm3, %ymm3   # vector acc = 0
    xorpd %xmm2, %xmm2, %xmm2    # scalar acc = 0
    xorq %rdx, %rdx              # k = 0
.Lkloop:
    // if m - k >= 4, process 4 doubles
    movq %r13, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl .Lk_tail

    vmovupd (%r9,%rdx,8), %ymm0
    vmovupd (%r10,%rdx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm0, %ymm3, %ymm3
    addq $4, %rdx
    jmp .Lkloop

.Lk_tail:
    // scalar remainder
    cmpq %r13, %rdx
    jge .Lk_done
    movsd (%r9,%rdx,8), %xmm0
    movsd (%r10,%rdx,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2
    incq %rdx
    jmp .Lk_tail

.Lk_done:
    // reduce vector accumulator to scalar and add to scalar acc
    vextractf128 $1, %ymm3, %xmm1
    vaddpd %xmm1, %xmm3, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2    # xmm2 = dot product

    // result = beta * C[i][j] + alpha * dot
    vmulsd %xmm12, %xmm2, %xmm2   # alpha * dot
    movsd (%r8,%rcx,8), %xmm0     # load old C[i][j]
    vmulsd %xmm13, %xmm0, %xmm0   # beta * old
    vaddsd %xmm2, %xmm0, %xmm0
    movsd %xmm0, (%r8,%rcx,8)     # store back

    incq %rcx
    jmp .Linner

.Lnext_i:
    incq %rbx
    jmp .Louter

.Ldone:
    vzeroupper
    // restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
