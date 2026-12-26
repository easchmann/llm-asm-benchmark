# mm2: D = alpha * (A * B) * C + beta * D, with tmp as scratch.
# A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj, row-major.
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX/AVX2 (no AVX-512).

    .text
    .p2align 4
    .globl mm2
    .type  mm2, @function
mm2:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $48, %rsp

    # Stack frame layout (offsets from rsp):
    #   0: alpha      8: beta
    #  16: ni        24: nj        32: nk        40: nl
    vmovsd %xmm0, (%rsp)            # alpha
    vmovsd %xmm1, 8(%rsp)           # beta
    movq  %rdi, 16(%rsp)            # ni
    movq  %rsi, 24(%rsp)            # nj
    movq  %rdx, 32(%rsp)            # nk
    movq  %rcx, 40(%rsp)            # nl

    # Pointer registers (callee-saved):
    movq  %r8,  %r12                # r12 = tmp
    movq  %r9,  %rbx                # rbx = A
    movq  104(%rsp), %r13           # r13 = B  (first stack arg)
    movq  112(%rsp), %r14           # r14 = C
    movq  120(%rsp), %r15           # r15 = D

# ---------------------------------------------------------------
# Phase 1: tmp[i][j] = sum_k A[i][k] * B[k][j]
# ---------------------------------------------------------------
    xorl  %r10d, %r10d              # i = 0
.Lp1_i:
    cmpq  16(%rsp), %r10
    jge   .Lp1_i_done

    # tmprow = tmp + i*nj*8
    movq  %r10, %rax
    imulq 24(%rsp), %rax
    shlq  $3, %rax
    leaq  (%r12,%rax), %rdi

    # zero the tmp row
    vxorpd %ymm1, %ymm1, %ymm1
    movq  24(%rsp), %rax
.Lz_v:
    cmpq  $4, %rax
    jb    .Lz_tail
    vmovupd %ymm1, (%rdi)
    addq  $32, %rdi
    subq  $4, %rax
    jmp   .Lz_v
.Lz_tail:
    testq %rax, %rax
    je    .Lz_done
    vxorpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    addq  $8, %rdi
    decq  %rax
    jmp   .Lz_tail
.Lz_done:

    xorl  %r11d, %r11d              # k = 0
.Lp1_k:
    cmpq  32(%rsp), %r11
    jge   .Lp1_k_done

    # a = A[i*nk + k]
    movq  %r10, %rax
    imulq 32(%rsp), %rax
    addq  %r11, %rax
    vmovsd (%rbx,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm0       # ymm0 = {a,a,a,a}

    # Brow = B + k*nj*8
    movq  %r11, %rax
    imulq 24(%rsp), %rax
    shlq  $3, %rax
    leaq  (%r13,%rax), %rsi

    # restore row pointer
    movq  %r10, %rax
    imulq 24(%rsp), %rax
    shlq  $3, %rax
    leaq  (%r12,%rax), %rdi

    # tmprow[j] += a * Brow[j]  for all j
    movq  24(%rsp), %rax
.Lp1_v:
    cmpq  $4, %rax
    jb    .Lp1_t
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%rdi), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    addq  $32, %rsi
    addq  $32, %rdi
    subq  $4, %rax
    jmp   .Lp1_v
.Lp1_t:
    testq %rax, %rax
    je    .Lp1_vd
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    addq  $8, %rsi
    addq  $8, %rdi
    decq  %rax
    jmp   .Lp1_t
.Lp1_vd:
    incq  %r11
    jmp   .Lp1_k
.Lp1_k_done:
    incq  %r10
    jmp   .Lp1_i
.Lp1_i_done:

# ---------------------------------------------------------------
# tmp *= alpha   (tmp = alpha * (A*B))
# ---------------------------------------------------------------
    vmovsd (%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0
    movq  %r12, %rdi
    movq  16(%rsp), %rax
    imulq 24(%rsp), %rax            # total = ni*nj
.Lsc_v:
    cmpq  $4, %rax
    jb    .Lsc_t
    vmulpd (%rdi), %ymm0, %ymm1
    vmovupd %ymm1, (%rdi)
    addq  $32, %rdi
    subq  $4, %rax
    jmp   .Lsc_v
.Lsc_t:
    testq %rax, %rax
    je    .Lsc_d
    vmulsd (%rdi), %xmm0, %xmm1
    vmovsd %xmm1, (%rdi)
    addq  $8, %rdi
    decq  %rax
    jmp   .Lsc_t
.Lsc_d:

# ---------------------------------------------------------------
# Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
# ---------------------------------------------------------------
    xorl  %r10d, %r10d              # i = 0
.Lp2_i:
    cmpq  16(%rsp), %r10
    jge   .Lp2_done

    # r8 = Drow = D + i*nl*8
    movq  %r10, %rax
    imulq 40(%rsp), %rax
    shlq  $3, %rax
    leaq  (%r15,%rax), %r8

    # r9 = tmprow = tmp + i*nj*8
    movq  %r10, %rax
    imulq 24(%rsp), %rax
    shlq  $3, %rax
    leaq  (%r12,%rax), %r9

    # scale D row by beta
    vmovsd 8(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0
    movq  %r8, %rdi
    movq  40(%rsp), %rax
.Lb_v:
    cmpq  $4, %rax
    jb    .Lb_t
    vmulpd (%rdi), %ymm0, %ymm1
    vmovupd %ymm1, (%rdi)
    addq  $32, %rdi
    subq  $4, %rax
    jmp   .Lb_v
.Lb_t:
    testq %rax, %rax
    je    .Lb_d
    vmulsd (%rdi), %xmm0, %xmm1
    vmovsd %xmm1, (%rdi)
    addq  $8, %rdi
    decq  %rax
    jmp   .Lb_t
.Lb_d:

    xorl  %r11d, %r11d              # k = 0
.Lp2_k:
    cmpq  24(%rsp), %r11
    jge   .Lp2_kd

    # t = tmprow[k]
    vmovsd (%r9,%r11,8), %xmm3
    vbroadcastsd %xmm3, %ymm0       # ymm0 = {t,t,t,t}

    # Crow = C + k*nl*8
    movq  %r11, %rax
    imulq 40(%rsp), %rax
    shlq  $3, %rax
    leaq  (%r14,%rax), %rsi

    movq  %r8, %rdi                 # rdi = Drow
    # Drow[j] += t * Crow[j]  for all j
    movq  40(%rsp), %rax
.Lp2_v:
    cmpq  $4, %rax
    jb    .Lp2_t
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%rdi), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    addq  $32, %rsi
    addq  $32, %rdi
    subq  $4, %rax
    jmp   .Lp2_v
.Lp2_t:
    testq %rax, %rax
    je    .Lp2_vd
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    addq  $8, %rsi
    addq  $8, %rdi
    decq  %rax
    jmp   .Lp2_t
.Lp2_vd:
    incq  %r11
    jmp   .Lp2_k
.Lp2_kd:
    incq  %r10
    jmp   .Lp2_i
.Lp2_done:

    addq  $48, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
    .size mm2, .-mm2
