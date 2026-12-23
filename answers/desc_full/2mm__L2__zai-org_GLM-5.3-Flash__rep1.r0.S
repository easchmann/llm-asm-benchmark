# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# D = alpha*A*B*C + beta*D,  tmp (ni x nj) used as scratch for alpha*A*B.
# Row-major matrices; A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl.
#
# GNU assembler, AT&T syntax, System V x86-64 Linux. Uses AVX only.

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $88, %rsp

    mov    %rdi, %r12              # ni
    mov    %rsi, %r13              # nj
    mov    %rdx, %r14              # nk
    mov    %rcx, %r15              # nl
    mov    %r8,  %rax
    mov    %rax, -48(%rbp)         # tmp
    mov    %r9,  %rax
    mov    %rax, -56(%rbp)         # A
    mov    16(%rbp), %rax
    mov    %rax, -64(%rbp)         # B
    mov    24(%rbp), %rax
    mov    %rax, -72(%rbp)         # C
    mov    32(%rbp), %rax
    mov    %rax, -80(%rbp)         # D
    vmovsd %xmm0, -88(%rbp)        # alpha
    vmovsd %xmm1, -96(%rbp)        # beta

    # ---- Phase 1: tmp = alpha * A * B -----------------------------------
    xor    %rbx, %rbx              # i = 0
.Li1:
    cmp    %r12, %rbx
    jge    .Li1done

    mov    %rbx, %rax
    imul   %r13, %rax
    mov    -48(%rbp), %r10
    add    %rax, %r10              # r10 = tmprow = tmp + i*nj

    mov    %rbx, %rax
    imul   %r14, %rax
    mov    -56(%rbp), %r11
    add    %rax, %r11              # r11 = arow = A + i*nk

    vxorpd %ymm4, %ymm4, %ymm4     # zero vector
    xor    %rdi, %rdi              # j = 0
.Lz:
    mov    %r13, %rax
    sub    %rdi, %rax
    cmp    $4, %rax
    jl     .Lzs
    vmovupd %ymm4, (%r10,%rdi,8)
    add    $4, %rdi
    jmp    .Lz
.Lzs:
    cmp    %r13, %rdi
    jge    .Lzdone
    vmovsd %xmm4, (%r10,%rdi,8)
    inc    %rdi
    jmp    .Lzs
.Lzdone:

    xor    %rsi, %rsi              # k = 0
.Lk:
    cmp    %r14, %rsi
    jge    .Lkdone

    # a = alpha * A[i][k]
    vmovsd (%r11,%rsi,8), %xmm3
    vmulsd -88(%rbp), %xmm3, %xmm3
    vmovsd %xmm3, -104(%rbp)
    vbroadcastsd -104(%rbp), %ymm2

    # brow = B + k*nj
    mov    %rsi, %rax
    imul   %r13, %rax
    mov    -64(%rbp), %r9
    add    %rax, %r9               # r9 = brow

    # tmprow[j] += a * brow[j]
    xor    %rdi, %rdi              # j = 0
.Lj1:
    mov    %r13, %rax
    sub    %rdi, %rax
    cmp    $4, %rax
    jl     .Lj1s
    vmulpd (%r9,%rdi,8), %ymm2, %ymm0
    vaddpd (%r10,%rdi,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rdi,8)
    add    $4, %rdi
    jmp    .Lj1
.Lj1s:
    cmp    %r13, %rdi
    jge    .Lj1done
    vmulsd (%r9,%rdi,8), %xmm2, %xmm4
    vmovsd (%r10,%rdi,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r10,%rdi,8)
    inc    %rdi
    jmp    .Lj1s
.Lj1done:
    inc    %rsi
    jmp    .Lk
.Lkdone:
    inc    %rbx
    jmp    .Li1
.Li1done:

    # =====================================================================
    # Phase 2: D = beta*D + tmp*C
    #   for each row i: scale D row by beta, then for each j add trow[j]*C row j
    # =====================================================================
    xor    %rbx, %rbx              # i = 0
.Li2:
    cmp    %r12, %rbx
    jge    .Li2done

    # drow = D + i*nl
    mov    %rbx, %rax
    imul   %r15, %rax
    mov    -80(%rbp), %r10
    add    %rax, %r10              # r10 = drow

    # trow = tmp + i*nj
    mov    %rbx, %rax
    imul   %r13, %rax
    mov    -48(%rbp), %r11
    add    %rax, %r11              # r11 = trow

    # scale D row by beta
    vbroadcastsd -96(%rbp), %ymm1
    xor    %rdi, %rdi              # l = 0
.Lds:
    mov    %r15, %rax
    sub    %rdi, %rax
    cmp    $4, %rax
    jl     .Ldss
    vmovupd (%r10,%rdi,8), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rdi,8)
    add    $4, %rdi
    jmp    .Lds
.Ldss:
    cmp    %r15, %rdi
    jge    .Ldsdone
    vmovsd (%r10,%rdi,8), %xmm0
    vmulsd -96(%rbp), %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rdi,8)
    inc    %rdi
    jmp    .Ldss
.Ldsdone:

    # accumulate: for j: drow[l] += trow[j] * crow[l]
    xor    %rsi, %rsi              # j = 0
.Lj2:
    cmp    %r13, %rsi
    jge    .Lj2done

    vmovsd (%r11,%rsi,8), %xmm3
    vmovsd %xmm3, -104(%rbp)
    vbroadcastsd -104(%rbp), %ymm1

    # crow = C + j*nl
    mov    %rsi, %rax
    imul   %r15, %rax
    mov    -72(%rbp), %r9
    add    %rax, %r9               # r9 = crow

    xor    %rdi, %rdi              # l = 0
.Ll:
    mov    %r15, %rax
    sub    %rdi, %rax
    cmp    $4, %rax
    jl     .Lls
    vmulpd (%r9,%rdi,8), %ymm1, %ymm0
    vaddpd (%r10,%rdi,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rdi,8)
    add    $4, %rdi
    jmp    .Ll
.Lls:
    cmp    %r15, %rdi
    jge    .Lldone
    vmulsd (%r9,%rdi,8), %xmm1, %xmm0
    vaddsd (%r10,%rdi,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rdi,8)
    inc    %rdi
    jmp    .Lls
.Lldone:
    inc    %rsi
    jmp    .Lj2
.Lj2done:
    inc    %rbx
    jmp    .Li2
.Li2done:

    vzeroupper
    add    $88, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size mm2, .-mm2
