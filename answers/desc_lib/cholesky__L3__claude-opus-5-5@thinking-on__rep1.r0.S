    .text
    .globl cholesky
    .type cholesky, @function
# long cholesky(long n, double *A)
# rdi = n, rsi = A
cholesky:
    xorq    %r8, %r8                # j = 0
    movq    %rdi, %rdx
    shlq    $3, %rdx                # row stride in bytes
    movq    %rsi, %r9               # r9 = &A[j][0]
    vxorpd  %xmm5, %xmm5, %xmm5     # constant 0.0

.Lj_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    movq    %r8, %rax
    andq    $-4, %rax               # vector limit for k loop

    # ---- diagonal: s = A[j][j] - dot(row j, row j) ----
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rcx, %rcx
.Ld_vec:
    cmpq    %rax, %rcx
    jge     .Ld_red
    vmovupd (%r9,%rcx,8), %ymm3
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rcx
    jmp     .Ld_vec
.Ld_red:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
.Ld_tail:
    cmpq    %r8, %rcx
    jge     .Ld_end
    vmovsd  (%r9,%rcx,8), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rcx
    jmp     .Ld_tail
.Ld_end:
    vmovsd  (%r9,%r8,8), %xmm0
    vsubsd  %xmm2, %xmm0, %xmm0     # s
    vucomisd %xmm5, %xmm0
    jbe     .Lfail                  # s <= 0 or NaN
    vsqrtsd %xmm0, %xmm0, %xmm4     # d
    vmovsd  %xmm4, (%r9,%r8,8)

    # ---- column below diagonal ----
    leaq    1(%r8), %r10            # i = j+1
    leaq    (%r9,%rdx), %r11        # r11 = &A[i][0]
.Li_loop:
    cmpq    %rdi, %r10
    jge     .Li_end

    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rcx, %rcx
.Lo_vec:
    cmpq    %rax, %rcx
    jge     .Lo_red
    vmovupd (%r9,%rcx,8), %ymm3
    vmulpd  (%r11,%rcx,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rcx
    jmp     .Lo_vec
.Lo_red:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
.Lo_tail:
    cmpq    %r8, %rcx
    jge     .Lo_end
    vmovsd  (%r9,%rcx,8), %xmm3
    vmulsd  (%r11,%rcx,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rcx
    jmp     .Lo_tail
.Lo_end:
    vmovsd  (%r11,%r8,8), %xmm0
    vsubsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r8,8)

    incq    %r10
    addq    %rdx, %r11
    jmp     .Li_loop
.Li_end:
    incq    %r8
    addq    %rdx, %r9
    jmp     .Lj_loop

.Lfail:
    leaq    1(%r8), %rax
    vzeroupper
    ret

.Ldone:
    xorl    %eax, %eax
    vzeroupper
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
