    .text
    .globl gemver

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV: rdi=n, xmm0=alpha, xmm1=beta, rcx=A, r8=u1, r9=v1,
#       stack: u2, v2, w, x, y, z

gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp                 # align stack to 16

    movq %rdi, %rbx               # n
    movq %rcx, %r12               # A
    movq %r8, %r15                # u1
    movq %r9, %r8                 # v1

    # Stack args after 5 pushes + sub: offset = 48 + 8 = 56? Actually:
    # initial rsp after sub is old_rsp - 48 (5 pushes) - 8 = old_rsp - 56.
    # original stack args are at old_rsp+8, +16, ...
    # So now they are at %rsp+56, +64, +72, ...
    movq 56(%rsp), %r9            # u2
    movq 64(%rsp), %r10           # v2
    movq 72(%rsp), %r11           # w
    movq 80(%rsp), %r13           # x
    movq 88(%rsp), %r14           # y
    movq 96(%rsp), %rsi           # z

    vmovapd %xmm0, %xmm13         # alpha
    vmovapd %xmm1, %xmm14         # beta

    # row_stride = n*8
    movq %rbx, %rdx
    shlq $3, %rdx                 # rdx = n*8

    # ------------------------------------------------------------
    # Loop 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # i in rcx, j in rdi
    xorq %rcx, %rcx
L1_outer:
    cmpq %rbx, %rcx
    jge L1_done

    # u1[i], u2[i]
    movsd (%r15,%rcx,8), %xmm10
    movsd (%r9,%rcx,8), %xmm11
    vbroadcastsd %xmm10, %ymm8
    vbroadcastsd %xmm11, %ymm9

    # row base
    movq %r12, %rax
    movq %rdx, %rsi
    imulq %rcx, %rsi
    addq %rsi, %rax               # rax = A + i*row_stride

    xorq %rdi, %rdi
L1_inner:
    cmpq %rbx, %rdi
    jge L1_next_i

    # vector part: 4 doubles
    vmovapd (%r8,%rdi,8), %ymm0   # v1[j..j+3]
    vmovapd (%r10,%rdi,8), %ymm1  # v2[j..j+3]
    vmulpd %ymm8, %ymm0, %ymm0
    vmulpd %ymm9, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vmovapd (%rax,%rdi,8), %ymm2
    vaddpd %ymm0, %ymm2, %ymm2
    vmovapd %ymm2, (%rax,%rdi,8)

    addq $4, %rdi
    cmpq %rbx, %rdi
    jl L1_inner

    # scalar tail
L1_tail:
    cmpq %rbx, %rdi
    jge L1_next_i
    movsd (%rax,%rdi,8), %xmm2
    movsd (%r8,%rdi,8), %xmm0
    movsd (%r10,%rdi,8), %xmm1
    mulsd %xmm10, %xmm0
    mulsd %xmm11, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rax,%rdi,8)
    incq %rdi
    jmp L1_tail

L1_next_i:
    incq %rcx
    jmp L1_outer
L1_done:

    # ------------------------------------------------------------
    # Loop 2: x[i] += beta * sum_j(A[j*n+i]*y[j])
    # Restructured: for j: x[i] += beta*y[j] * A[j*n+i]
    xorq %rcx, %rcx               # j
L2_outer:
    cmpq %rbx, %rcx
    jge L2_done

    # scalar = beta*y[j]
    movsd (%r14,%rcx,8), %xmm0
    mulsd %xmm14, %xmm0
    vbroadcastsd %xmm0, %ymm15

    # row base = A + j*row_stride
    movq %r12, %rax
    movq %rdx, %rsi
    imulq %rcx, %rsi
    addq %rsi, %rax

    xorq %rdi, %rdi               # i
L2_inner:
    cmpq %rbx, %rdi
    jge L2_next_j

    vmovapd (%rax,%rdi,8), %ymm0  # A[j*n+i..]
    vmovapd (%r13,%rdi,8), %ymm1  # x[i..]
    vmulpd %ymm15, %ymm0, %ymm0
    vaddpd %ymm0, %ymm1, %ymm1
    vmovapd %ymm1, (%r13,%rdi,8)

    addq $4, %rdi
    cmpq %rbx, %rdi
    jl L2_inner

L2_tail:
    cmpq %rbx, %rdi
    jge L2_next_j
    movsd (%rax,%rdi,8), %xmm0
    movsd (%r13,%rdi,8), %xmm1
    mulsd %xmm15, %xmm0          # scalar is in low lane of ymm15
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%rdi,8)
    incq %rdi
    jmp L2_tail

L2_next_j:
    incq %rcx
    jmp L2_outer
L2_done:

    # ------------------------------------------------------------
    # Loop 3: x[i] += z[i]
    xorq %rcx, %rcx
L3:
    cmpq %rbx, %rcx
    jge L3_done

    vmovapd (%r13,%rcx,8), %ymm0
    vmovapd (%rsi,%rcx,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vmovapd %ymm0, (%r13,%rcx,8)

    addq $4, %rcx
    cmpq %rbx, %rcx
    jl L3

L3_tail:
    cmpq %rbx, %rcx
    jge L3_done
    movsd (%r13,%rcx,8), %xmm0
    movsd (%rsi,%rcx,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%rcx,8)
    incq %rcx
    jmp L3_tail
L3_done:

    # ------------------------------------------------------------
    # Loop 4: w[i] += alpha * sum_j(A[i*n+j]*x[j])
    xorq %rcx, %rcx               # i
L4_outer:
    cmpq %rbx, %rcx
    jge L4_done

    movq %r12, %rax
    movq %rdx, %rsi
    imulq %rcx, %rsi
    addq %rsi, %rax               # A row i

    vxorps %ymm15, %ymm15, %ymm15 # accumulator

    xorq %rdi, %rdi               # j
L4_inner:
    cmpq %rbx, %rdi
    jge L4_acc

    vmovapd (%rax,%rdi,8), %ymm0  # A[i*n+j..]
    vmovapd (%r13,%rdi,8), %ymm1  # x[j..]
    vmulpd %ymm13, %ymm0, %ymm0   # alpha*A
    vmulpd %ymm0, %ymm1, %ymm0    # alpha*A*x
    vaddpd %ymm0, %ymm15, %ymm15

    addq $4, %rdi
    cmpq %rbx, %rdi
    jl L4_inner

L4_tail:
    cmpq %rbx, %rdi
    jge L4_acc
    movsd (%rax,%rdi,8), %xmm0
    movsd (%r13,%rdi,8), %xmm1
    mulsd %xmm13, %xmm0
    mulsd %xmm0, %xmm1
    vaddsd %xmm1, %xmm15, %xmm15
    incq %rdi
    jmp L4_tail

L4_acc:
    vextractf128 $1, %ymm15, %xmm0
    vaddpd %xmm0, %xmm15, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm3
    movsd (%r11,%rcx,8), %xmm1   # w[i]
    addsd %xmm3, %xmm1
    movsd %xmm1, (%r11,%rcx,8)

    incq %rcx
    jmp L4_outer
L4_done:

    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
