    .text
    .globl spmv
    .type spmv, @function

spmv:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Save arguments in callee-saved registers
    mov    %rdi, %r12           # nrows
    mov    %rdx, %r14           # rowptr
    mov    %rcx, %r15           # col
    # r8 = val
    # r9 = x
    # 16(%rbp) = y

    xor    %r10, %r10           # i = 0

.Lrow_loop:
    cmp    %r12, %r10
    jge    .Ldone

    mov    (%r14,%r10,8), %rax     # rowptr[i]
    mov    8(%r14,%r10,8), %rbx    # rowptr[i+1]
    cmp    %rax, %rbx
    je     .Lempty_row

    vxorpd %ymm0, %ymm0, %ymm0     # sum = 0
    mov    %rax, %r11              # k = rowptr[i]

.Lnz_loop:
    lea    4(%r11), %rax
    cmp    %rax, %rbx
    jl     .Lscalar_tail

    # Load 4 column indices
    mov    (%r15,%r11,8), %rdi     # col[k]
    mov    8(%r15,%r11,8), %rsi    # col[k+1]
    mov    16(%r15,%r11,8), %rdx   # col[k+2]
    mov    24(%r15,%r11,8), %rcx   # col[k+3]

    # Load 4 values from val
    vmovupd (%r8,%r11,8), %ymm1

    # Build vector of x values: xmm2 = [x0, x1, x2, x3]
    vmovsd (%r9,%rdi,8), %xmm2     # xmm2 = [x0, 0]
    vmovsd (%r9,%rsi,8), %xmm3     # xmm3 = [x1, 0]
    vmovsd (%r9,%rdx,8), %xmm4     # xmm4 = [x2, 0]
    vmovsd (%r9,%rcx,8), %xmm5     # xmm5 = [x3, 0]
    
    vunpcklpd %xmm3, %xmm2, %xmm2  # xmm2 = [x0, x1]
    vunpcklpd %xmm5, %xmm4, %xmm4  # xmm4 = [x2, x3]
    vinsertf128 $1, %xmm4, %ymm2, %ymm2  # ymm2 = [x0, x1, x2, x3]

    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    add    $4, %r11
    jmp    .Lnz_loop

.Lscalar_tail:
    cmp    %rbx, %r11
    jge    .Lreduce

    mov    (%r15,%r11,8), %rdi
    movsd  (%r8,%r11,8), %xmm1
    mulsd  (%r9,%rdi,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc    %r11
    jmp    .Lscalar_tail

.Lreduce:
    # Reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    mov     16(%rbp), %rax
    movsd   %xmm0, (%rax,%r10,8)
    inc     %r10
    jmp     .Lrow_loop

.Lempty_row:
    mov     16(%rbp), %rax
    movq    $0, (%rax,%r10,8)
    inc     %r10
    jmp     .Lrow_loop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size spmv, .-spmv
