.text
.globl jacobi1d

# jacobi1d(long tsteps, long n, double *A, double *B)
# rdi: tsteps
# rsi: n
# rdx: A
# rcx: B

jacobi1d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          # tsteps
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # B

    cmp     $3, %r13
    jl      .L_exit

    # ymm8 = xmm8 = 3.0
    movabs  $0x4008000000000000, %rax
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm8

    mov     %r13, %r8
    sub     $5, %r8             # r8 = n-5  (vector loop bound)
    mov     %r13, %r9
    sub     $1, %r9             # r9 = n-1  (scalar loop upper, exclusive)

.L_tsteps:
    test    %r12, %r12
    jle     .L_exit
    dec     %r12

    # -------- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3, i = 1..n-2 --------
    xor     %r11, %r11
    test    %r8, %r8
    jle     .L_p1_scalar

    lea     8(%r14), %rdi       # &A[1 + r11]
    lea     8(%r15), %r10       # &B[1 + r11]

.L_p1_vec:
    vmovupd -8(%rdi), %ymm1     # A[i-1..i+2]
    vmovupd (%rdi),  %ymm2     # A[i..i+3]
    vmovupd 8(%rdi),  %ymm3     # A[i+1..i+4]
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm5
    vdivpd  %ymm8, %ymm5, %ymm6
    vmovupd %ymm6, (%r10)
    add     $32, %rdi
    add     $32, %r10
    add     $4, %r11
    cmp     %r8, %r11
    jl      .L_p1_vec

.L_p1_scalar:
    lea     1(%r11), %rbx       # i
    cmp     %r9, %rbx
    jge     .L_p1_done

.L_p1_scalar_lp:
    lea     (%r14, %rbx, 8), %rax
    vmovsd  -8(%rax), %xmm1
    vaddsd  (%rax), %xmm1, %xmm1
    vaddsd  8(%rax), %xmm1, %xmm1
    vdivsd  %xmm8, %xmm1, %xmm1
    lea     (%r15, %rbx, 8), %rdx
    vmovsd  %xmm1, (%rdx)
    inc     %rbx
    cmp     %r9, %rbx
    jl      .L_p1_scalar_lp

.L_p1_done:

    # -------- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3, i = 1..n-2 --------
    xor     %r11, %r11
    test    %r8, %r8
    jle     .L_p2_scalar

    lea     8(%r15), %rdi
    lea     8(%r14), %r10

.L_p2_vec:
    vmovupd -8(%rdi), %ymm1
    vmovupd (%rdi),  %ymm2
    vmovupd 8(%rdi),  %ymm3
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm5
    vdivpd  %ymm8, %ymm5, %ymm6
    vmovupd %ymm6, (%r10)
    add     $32, %rdi
    add     $32, %r10
    add     $4, %r11
    cmp     %r8, %r11
    jl      .L_p2_vec

.L_p2_scalar:
    lea     1(%r11), %rbx
    cmp     %r9, %rbx
    jge     .L_p2_done

.L_p2_scalar_lp:
    lea     (%r15, %rbx, 8), %rax
    vmovsd  -8(%rax), %xmm1
    vaddsd  (%rax), %xmm1, %xmm1
    vaddsd  8(%rax), %xmm1, %xmm1
    vdivsd  %xmm8, %xmm1, %xmm1
    lea     (%r14, %rbx, 8), %rdx
    vmovsd  %xmm1, (%rdx)
    inc     %rbx
    cmp     %r9, %rbx
    jl      .L_p2_scalar_lp

.L_p2_done:
    jmp     .L_tsteps

.L_exit:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    vzeroupper
    ret
