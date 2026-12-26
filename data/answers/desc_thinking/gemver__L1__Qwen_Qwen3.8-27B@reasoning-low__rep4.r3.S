.code64
.text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V ABI:
#   rdi=n, xmm0=alpha, xmm1=beta, rdx=A, rcx=u1, r8=v1, r9=u2
#   [rsp+8]=v2, [rsp+16]=w, [rsp+24]=x, [rsp+32]=y, [rsp+40]=z

gemver:
    pushq  %r15
    pushq  %r14
    pushq  %r13
    pushq  %r12
    pushq  %rbx
    pushq  %rbp
    subq   $32, %rsp

    # Stack frame (offsets from current rsp):
    # [rsp+0]  = alpha
    # [rsp+8]  = beta
    # [rsp+16] = broadcast scratch
    # [rsp+24] = broadcast scratch
    # [rsp+32] = saved rbp
    # [rsp+40] = saved rbx
    # [rsp+48] = saved r12
    # [rsp+56] = saved r13
    # [rsp+64] = saved r14
    # [rsp+72] = saved r15
    # [rsp+80] = return address
    # [rsp+88] = v2
    # [rsp+96] = w
    # [rsp+104] = x
    # [rsp+14] = y
    # [rsp+120] = z

    movsd  %xmm0, 0(%rsp)
    movsd  %xmm1, 8(%rsp)

    movq   %rdi, %r12
    movq   %rdx, %r13
    movq   %rcx, %r14
    movq   %r8,  %r15
    movq   %r9,  %rbx
    movq   88(%rsp),  %rbp
    movq   96(%rsp),  %r11
    movq   104(%rsp), %rdi
    movq   112(%rsp), %r8
    movq   120(%rsp), %r9

    movsd  0(%rsp), %xmm6
    movsd  8(%rsp), %xmm7

    # ============================================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    xorq   %r10, %r10
.p1_outer:
    cmpq   %r10, %r12
    jge    .phase2

    vmovsd (%r14, %r10, 8), %xmm0
    vmovsd (%rbx, %r10, 8), %xmm1
    movsd  %xmm0, 16(%rsp)
    movsd  %xmm1, 24(%rsp)
    vpbroadcastsd 16(%rsp), %ymm0
    vpbroadcastsd 24(%rsp), %ymm1

    movq   %r10, %rax
    imulq  %r12, %rax
    leaq   (%r13, %rax, 8), %rcx
    movq   %r15, %rdx
    movq   %rbp, %rsi
    movq   %r12, %rax
    shrq   $3, %rax

.p1_vec:
    testq  %rax, %rax
    je     .p1_scalar
    vmovupd (%rdx), %ymm2
    vmulpd %ymm0, %ymm2
    vmovupd (%rsi), %ymm3
    vmulpd %ymm1, %ymm3
    vaddpd %ymm3, %ymm2
    vaddpd (%rcx), %ymm2
    vmovupd %ymm2, (%rcx)
    addq   $64, %rcx
    addq   $64, %rdx
    addq   $64, %rsi
    decq   %rax
    jne    .p1_vec
    jmp    .p1_done

.p1_scalar:
    movq   %r12, %rax
    andq   $7, %rax
.p1_scalar_loop:
    testq  %rax, %rax
    je     .p1_done
    vmovsd (%rdx), %xmm2
    vmulsd %xmm0, %xmm2
    vmovsd (%rsi), %xmm3
    vmulsd %xmm1, %xmm3
    vaddsd %xmm3, %xmm2
    vaddsd (%rcx), %xmm2
    movsd  %xmm2, (%rcx)
    addq   $8, %rcx
    addq   $8, %rdx
    addq   $8, %rsi
    decq   %rax
    jne    .p1_scalar_loop

.p1_done:
    incq   %r10
    jmp    .p1_outer

    # ============================================================
    # Phase 2: x[col] += beta * sum_j A[j][col] * y[j]
    # ============================================================
.phase2:
    xorq   %r10, %r10
.p2_group:
    cmpq   %r10, %r12
    jge    .phase3

    movq   %r12, %rax
    subq   %r10, %rax
    cmpq   $8, %rax
    jb     .p2_tail

    vpxor  %ymm0, %ymm0, %ymm0
    leaq   (%r13, %r10, 8), %rcx
    movq   %r12, %rdx
    salq   $3, %rdx
    xorq   %rax, %rax

.p2_inner:
    cmpq   %rax, %r12
    jge    .p2_store
    vmovsd (%r8, %rax, 8), %xmm1
    movsd  %xmm1, 16(%rsp)
    vpbroadcastsd 16(%rsp), %ymm1
    movq   %rax, %rsi
    imulq  %rdx, %rsi
    vmovupd (%rcx, %rsi), %ymm2
    vmulpd %ymm2, %ymm1
    vaddpd %ymm1, %ymm0
    incq   %rax
    jmp    .p2_inner

.p2_store:
    movsd  %xmm7, 16(%rsp)
    vpbroadcastsd 16(%rsp), %ymm1
    vmulpd %ymm0, %ymm1
    vaddpd (%rdi, %r10, 8), %ymm1
    vmovupd %ymm1, (%rdi, %r10, 8)
    addq   $8, %r10
    jmp    .p2_group

.p2_tail:
    movq   %r10, %rax
.p2_tail_col:
    cmpq   %rax, %r12
    jge    .phase3
    xorpd  %xmm0, %xmm0
    xorq   %rcx, %rcx
.p2_tail_inner:
    cmpq   %rcx, %r12
    jge    .p2_tail_store
    movq   %rcx, %rdx
    imulq  %r12, %rdx
    addq   %rax, %rdx
    salq   $3, %rdx
    addq   %r13, %rdx
    vmovsd (%r8, %rcx, 8), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0
    incq   %rcx
    jmp    .p2_tail_inner

.p2_tail_store:
    vmulsd %xmm7, %xmm0
    vaddsd (%rdi, %rax, 8), %xmm0
    movsd  %xmm0, (%rdi, %rax, 8)
    incq   %rax
    jmp    .p2_tail_col

    # ============================================================
    # Phase 3: x[i] += z[i]
    # ============================================================
.phase3:
    movq   %r12, %rax
    shrq   $3, %rax
    xorq   %rcx, %rcx
.p3_vec:
    testq  %rax, %rax
    je     .p3_scalar
    vmovupd (%r9, %rcx), %ymm0
    vaddpd (%rdi, %rcx), %ymm0
    vmovupd %ymm0, (%rdi, %rcx)
    addq   $64, %rcx
    decq   %rax
    jne    .p3_vec

.p3_scalar:
    movq   %r12, %rax
    andq   $7, %rax
.p3_scalar_loop:
    testq  %rax, %rax
    je     .phase4
    vmovsd (%r9, %rcx), %xmm0
    vaddsd (%rdi, %rcx), %xmm0
    movsd  %xmm0, (%rdi, %rcx)
    addq   $8, %rcx
    decq   %rax
    jne    .p3_scalar_loop

    # ============================================================
    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ============================================================
.phase4:
    xorq   %r10, %r10
.p4_outer:
    cmpq   %r10, %r12
    jge    .epilogue
    movq   %r10, %rax
    imulq  %r12, %rax
    leaq   (%r13, %rax, 8), %rcx
    vpxor  %ymm0, %ymm0, %ymm0
    xorpd  %xmm1, %xmm1
    movq   %r12, %rax
    shrq   $3, %rax
    xorq   %rdx, %rdx
.p4_inner:
    testq  %rax, %rax
    je     .p4_tail
    vmovupd (%rcx, %rdx), %ymm2
    vmovupd (%rdi, %rdx), %ymm3
    vmulpd %ymm3, %ymm2
    vaddpd %ymm2, %ymm0
    addq   $64, %rdx
    decq   %rax
    jne    .p4_inner

.p4_tail:
    movq   %r12, %rax
    andq   $7, %rax
.p4_tail_loop:
    testq  %rax, %rax
    je     .p4_reduce
    vmovsd (%rcx, %rdx), %xmm2
    vmovsd (%rdi, %rdx), %xmm3
    vmulsd %xmm3, %xmm2
    vaddsd %xmm2, %xmm1
    addq   $8, %rdx
    decq   %rax
    jne    .p4_tail_loop

.p4_reduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2
    vshufpd $1, %xmm2, %xmm2
    vaddpd %xmm2, %xmm2
    vaddsd %xmm1, %xmm2
    vmulsd %xmm6, %xmm2
    vaddsd (%r11, %r10, 8), %xmm2
    movsd  %xmm2, (%r11, %r10, 8)
    incq   %r10
    jmp    .p4_outer

.epilogue:
    vzeroupper
    addq   $32, %rsp
    popq   %rbp
    popq   %rbx
    popq   %r12
    popq   %r13
    popq   %r14
    popq   %r15
    ret

.size gemver, .-gemver
