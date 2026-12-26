    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    andq    $-32, %rsp
    subq    $64, %rsp

    movslq  %edi, %rax
    movq    %rax, 0(%rsp)           # tsteps
    movslq  %esi, %rax
    movq    %rax, 8(%rsp)           # n
    movq    %rdx, 16(%rsp)          # A
    movq    %rcx, 24(%rsp)          # B

    movq    8(%rsp), %rax
    cmpq    $3, %rax
    jl      .Lexit
    cmpq    $0, 0(%rsp)
    jle     .Lexit

    leaq    (,%rax,8), %rcx
    movq    %rcx, 32(%rsp)          # s1
    imulq   %rax, %rax
    leaq    (,%rax,8), %rcx
    movq    %rcx, 40(%rsp)          # s2

    vmovapd .LC0(%rip), %ymm15

.Lts_loop:
    movq    16(%rsp), %rdi
    movq    24(%rsp), %rsi
    movq    8(%rsp),  %rdx
    movq    32(%rsp), %rcx
    movq    40(%rsp), %r8
    call    stencil_pass

    movq    24(%rsp), %rdi
    movq    16(%rsp), %rsi
    movq    8(%rsp),  %rdx
    movq    32(%rsp), %rcx
    movq    40(%rsp), %r8
    call    stencil_pass

    movq    0(%rsp), %rax
    decq    %rax
    movq    %rax, 0(%rsp)
    jnz     .Lts_loop

.Lexit:
    movq    %rbp, %rsp
    popq    %rbp
    ret

# rdi = src, rsi = dst, rdx = n, rcx = s1, r8 = s2
# ymm15 = 0.125 x 4
stencil_pass:
    pushq   %rbp
    movq    %rsp, %rbp
    andq    $-32, %rsp
    subq    $96, %rsp

    movq    %rdi, 0(%rsp)           # src
    movq    %rsi, 8(%rsp)           # dst
    movq    %rdx, 16(%rsp)          # n
    movq    %rcx, 24(%rsp)          # s1
    movq    %r8,  32(%rsp)          # s2
    leaq    -2(%rdx), %rax
    movq    %rax, 40(%rsp)          # klim = n-2

    movq    $1, %r9                 # i
.Li_loop:
    movq    40(%rsp), %rax
    cmpq    %rax, %r9
    jg      .Lpass_done

    movq    %r9, %r10
    imulq   32(%rsp), %r10          # r10 = i*s2
    movq    %r10, %r11
    subq    32(%rsp), %r11          # r11 = (i-1)*s2
    movq    %r10, %r12
    addq    32(%rsp), %r12          # r12 = (i+1)*s2

    movq    %r10, %r13
    addq    0(%rsp), %r13           # r13 = &src[i][0][0]

    movq    $1, %r14                # j
.Lj_loop:
    movq    40(%rsp), %rax
    cmpq    %rax, %r14
    jg      .Li_next

    movq    %r14, %rax
    imulq   24(%rsp), %rax          # rax = j*s1

    movq    %rax, %r8
    addq    %r13, %r8               # r8 = &src[i][j][0]
    movq    24(%rsp), %rcx
    leaq    (%r8,%rcx), %rbx        # rbx = &src[i][j+1][0]
    movq    %r8, %rsi
    subq    %rcx, %rsi              # rsi = &src[i][j-1][0]

    movq    %r11, %rdx
    addq    0(%rsp), %rdx
    addq    %rax, %rdx              # rdx = &src[i-1][j][0]

    movq    %r12, %rdi
    addq    0(%rsp), %rdi
    addq    %rax, %rdi              # rdi = &src[i+1][j][0]

    movq    8(%rsp), %rcx
    addq    %r10, %rcx
    addq    %rax, %rcx              # rcx = &dst[i][j][0]

    movq    $8, %r12                # byte offset = 8 (k=1)
.Lk_loop:
    movq    %r12, %rax
    shrq    $3, %rax
    movq    40(%rsp), %r11
    cmpq    %r11, %rax
    jg      .Lj_next

    vmovupd (%r8,%r12), %ymm0
    vmovupd -8(%r8,%r12), %ymm1
    vaddpd  8(%r8,%r12), %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    vmovupd (%rsi,%r12), %ymm1
    vaddpd  (%rbx,%r12), %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    vmovupd (%rdx,%r12), %ymm1
    vaddpd  (%rdi,%r12), %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    vmovupd %ymm0, (%rcx,%r12)

    addq    $32, %r12
    jmp     .Lk_loop

.Lj_next:
    incq    %r14
    jmp     .Lj_loop

.Li_next:
    incq    %r9
    jmp     .Li_loop

.Lpass_done:
    movq    %rbp, %rsp
    popq    %rbp
    ret

    .section .rodata
    .align 32
.LC0:
    .double 0.125
    .double 0.125
    .double 0.125
    .double 0.125

    .section .note.GNU-stack,"",@progbits
