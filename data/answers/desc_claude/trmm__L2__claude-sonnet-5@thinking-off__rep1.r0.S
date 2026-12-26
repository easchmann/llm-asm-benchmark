.text
.globl trmm
.type trmm,@function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov  %rdi, %r8          # m
    mov  %rsi, %r9          # n
    mov  %rdx, %r10         # A
    mov  %rcx, %r11         # B

    test %r8, %r8
    jle  .Ldone
    test %r9, %r9
    jle  .Ldone

    vbroadcastsd %xmm0, %ymm1

    lea  (,%r9,8), %r12     # r12 = n*8 (row stride in bytes for B)

    xor  %r13, %r13         # i = 0
.Lrow_loop:
    cmp  %r13, %r8
    jle  .Lrow_done

    mov  %r13, %rax
    imul %r12, %rax
    lea  (%r11, %rax), %r14   # r14 = &B[i*n]

    lea  1(%r13), %r15
.Lk_loop:
    cmp  %r15, %r8
    jle  .Lk_done

    mov  %r15, %rax
    imul %r8, %rax          # k*m
    add  %r13, %rax         # k*m + i
    lea  (%r10, %rax, 8), %rbx
    vmovsd (%rbx), %xmm2     # xmm2 = A[k][i]
    vbroadcastsd %xmm2, %ymm2

    mov  %r15, %rax
    imul %r12, %rax
    lea  (%r11, %rax), %rbp   # rbp = &B[k*n]

    xor  %rcx, %rcx           # j = 0
.Lj_loop_avx:
    mov  %r9, %rax
    sub  %rcx, %rax
    cmp  $4, %rax
    jl   .Lj_tail

    vmovupd (%r14, %rcx, 8), %ymm3
    vmovupd (%rbp, %rcx, 8), %ymm4
    vmulpd  %ymm4, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%r14, %rcx, 8)

    add  $4, %rcx
    jmp  .Lj_loop_avx

.Lj_tail:
    cmp  %r9, %rcx
    jge  .Lk_next

    vmovsd (%r14, %rcx, 8), %xmm3
    vmovsd (%rbp, %rcx, 8), %xmm4
    vmulsd %xmm4, %xmm2, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
    vmovsd %xmm3, (%r14, %rcx, 8)

    inc  %rcx
    jmp  .Lj_tail

.Lk_next:
    inc  %r15
    jmp  .Lk_loop

.Lk_done:
    xor  %rcx, %rcx
.Lscale_loop_avx:
    mov  %r9, %rax
    sub  %rcx, %rax
    cmp  $4, %rax
    jl   .Lscale_tail

    vmovupd (%r14, %rcx, 8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r14, %rcx, 8)

    add  $4, %rcx
    jmp  .Lscale_loop_avx

.Lscale_tail:
    cmp  %r9, %rcx
    jge  .Lscale_done

    vmovsd (%r14, %rcx, 8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%r14, %rcx, 8)

    inc  %rcx
    jmp  .Lscale_tail

.Lscale_done:
    inc  %r13
    jmp  .Lrow_loop

.Lrow_done:
.Ldone:
    pop  %rbp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

.size trmm, .-trmm
