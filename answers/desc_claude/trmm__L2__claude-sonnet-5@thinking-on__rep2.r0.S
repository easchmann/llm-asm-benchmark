.globl trmm
.text
.p2align 4
trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12        # r12 = m
    mov  %rsi, %r13        # r13 = n
    mov  %rdx, %r14        # r14 = ArowI (starts as A, row 0)
    mov  %rcx, %r15        # r15 = Bi    (starts as B, row 0)

    # broadcast alpha into ymm15 (kept constant for whole function)
    vbroadcastsd %xmm0, %ymm15

    # rdi = m*8  (A row stride in bytes)
    leaq (,%r12,8), %rdi
    # rsi = n*8  (B row stride in bytes)
    leaq (,%r13,8), %rsi

    # rcx = nvecBytes = (n & ~3) * 8   (bound for 4-wide AVX loop, in bytes)
    mov  %r13, %rax
    and  $-4, %rax
    shl  $3, %rax
    mov  %rax, %rcx

    xor  %rbx, %rbx        # i = 0

outer_loop:
    cmp  %r12, %rbx
    jge  outer_done

    # i8 = i*8
    leaq (,%rbx,8), %r8

    # k = i+1
    lea  1(%rbx), %r9
    # Bk = Bi + n*8   (row i+1 of B)
    lea  (%r15,%rsi), %r10
    # Arowk = ArowI + m*8  (row i+1 of A)
    lea  (%r14,%rdi), %r11

inner_loop:
    cmp  %r12, %r9
    jge  inner_done

    # a_ki = A[k*m + i], broadcast into ymm1
    vbroadcastsd (%r11,%r8), %ymm1

    xor  %rax, %rax
vec_acc_loop:
    cmp  %rcx, %rax
    jge  rem_acc_loop
    vmovupd (%r15,%rax), %ymm2
    vmovupd (%r10,%rax), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%rax)
    add  $32, %rax
    jmp  vec_acc_loop

rem_acc_loop:
    cmp  %rsi, %rax
    jge  inner_next
    movsd (%r15,%rax), %xmm2
    movsd (%r10,%rax), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r15,%rax)
    add  $8, %rax
    jmp  rem_acc_loop

inner_next:
    add  %rsi, %r10        # Bk += n*8
    add  %rdi, %r11        # Arowk += m*8
    inc  %r9
    jmp  inner_loop

inner_done:
    # scale row i of B by alpha
    xor  %rax, %rax
vec_scale_loop:
    cmp  %rcx, %rax
    jge  rem_scale_loop
    vmovupd (%r15,%rax), %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%rax)
    add  $32, %rax
    jmp  vec_scale_loop

rem_scale_loop:
    cmp  %rsi, %rax
    jge  outer_next
    movsd (%r15,%rax), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%r15,%rax)
    add  $8, %rax
    jmp  rem_scale_loop

outer_next:
    add  %rsi, %r15        # Bi += n*8
    add  %rdi, %r14        # ArowI += m*8
    inc  %rbx
    jmp  outer_loop

outer_done:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
