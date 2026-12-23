    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    # stack: [rsp+0] = 0.125 double constant, [rsp+8..24] scratch

    movabsq $0x3FC0000000000000, %rax
    movq    %rax, (%rsp)

    # layout:
    #  r12 = tsteps
    #  r13 = n
    #  r14 = 8*n          (row bytes)
    #  r15 = 8*n*n        (plane bytes)
    #  rbx = n-2          (last valid index)
    #  rbp = src pointer (swapped each step)
    #  r11 = dst pointer (swapped each step)
    movq    %rdi, %r12
    movq    %rsi, %r13
    leaq    (%rsi,%rsi), %r14     # 2n
    shl     $2, %r14              # 8n
    movq    %rsi, %r15
    imul    %rsi, %r15
    shl     $3, %r15              # 8*n*n
    movq    %rsi, %rbx
    decq    %rbx
    decq    %rbx                  # rbx = n-2
    movq    %rdx, %rbp
    movq    %rcx, %r11

    vbroadcastsd (%rsp), %ymm15   # ymm15 = 0.125

    movq    %rbx, %r10
    decq    %r10
    decq    %r10
    decq    %r10                  # r10 = n-5 (last k allowing full 4-wide vector)
                                  # if n-5 < 1, no vector iterations

.Ltime_loop:
    testq   %r12, %r12
    jz      .Ldone

    # i loop
    movq    $1, %r8               # i

.Li_loop:
    cmpq    %rbx, %r8
    jg      .Li_done

    movq    $1, %r9               # j

.Lj_loop:
    cmpq    %rbx, %r9
    jg      .Lj_done

    # byte offset of &top[i][j][0] = i*8n^2 + j*8n
    movq    %r8, %rax
    imul    %r15, %rax           # i * 8n^2
    movq    %r9, %rdx
    imul    %r14, %rdx           # j * 8n
    addq    %rdx, %rax           # offset

    leaq    (%rbp,%rax), %rdi    # rdi = src_line = &src[i][j][0]
    leaq    (%r11,%rax), %rsi    # rsi = dst_line = &dst[i][j][0]

    # ---- vector loop over k ----
    movq    $1, %rcx             # k = 1

.Lk_vec:
    movq    %r10, %rdx
    cmpq    %rdx, %rcx
    jg      .Lk_scalar

    # ptr_s = src_line + k*8  -> into rdx
    leaq    (%rdi,%rcx,8), %rdx  # rdx = &src[i][j][k]

    vmovupd (%rdx), %ymm0                # cur
    vmovupd 8(%rdx), %ymm1               # k+1
    vmovupd -8(%rdx), %ymm2              # k-1
    vmovupd (%rdx,%r14), %ymm3           # j+1
    vmovupd -8(%r14,%rdx), %ymm4         # j-1
    vmovupd (%rdx,%r15), %ymm5           # i+1
    vmovupd -8(%r15,%rdx), %ymm6         # i-1

    vaddpd  %ymm1, %ymm2, %ymm7
    vaddpd  %ymm3, %ymm4, %ymm8
    vaddpd  %ymm5, %ymm6, %ymm9
    vaddpd  %ymm7, %ymm8, %ymm7
    vaddpd  %ymm7, %ymm9, %ymm7          # ymm7 = 6-neighbor sum

    vaddpd  %ymm0, %ymm0, %ymm8          # 2c
    vaddpd  %ymm8, %ymm8, %ymm9          # 4c
    vaddpd  %ymm8, %ymm9, %ymm10         # 6c

    vsubpd  %ymm10, %ymm7, %ymm7
    vmulpd  %ymm15, %ymm7, %ymm7
    vaddpd  %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%rsi,%rcx,8)

    addq    $4, %rcx
    jmp     .Lk_vec

    # ---- scalar tail over k ----
.Lk_scalar:
    cmpq    %rbx, %rcx
    jg      .Lk_done

    leaq    (%rdi,%rcx,8), %rdx

    vmovsd  (%rdx), %xmm0
    vmovsd  8(%rdx), %xmm1
    vmovsd  -8(%rdx), %xmm2
    vmovsd  (%rdx,%r14), %xmm3
    vmovsd  -8(%r14,%rdx), %xmm4
    vmovsd  (%rdx,%r15), %xmm5
    vmovsd  -8(%r15,%rdx), %xmm6

    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm7, %xmm9, %xmm7

    vaddsd  %xmm0, %xmm0, %xmm8
    vaddsd  %xmm8, %xmm8, %xmm9
    vaddsd  %xmm8, %xmm9, %xmm10

    vsubsd  %xmm10, %xmm7, %xmm7
    vmulsd  (%rsp), %xmm7, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm7

    vmovsd  %xmm7, (%rsi,%rcx,8)

    incq    %rcx
    jmp     .Lk_scalar

.Lk_done:
    incq    %r9
    jmp     .Lj_loop

.Lj_done:
    incq    %r8
    jmp     .Li_loop

.Li_done:
    decq    %r12
    # swap src/dst
    xchg    %rbp, %r11
    jmp     .Ltime_loop

.Ldone:
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   heat3d, .-heat3d
