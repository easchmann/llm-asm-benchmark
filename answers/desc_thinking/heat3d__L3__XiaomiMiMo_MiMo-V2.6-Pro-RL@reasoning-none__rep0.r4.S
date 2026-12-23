    .globl heat3d
    .text
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rdi, %r13      # tsteps
    movq    %rsi, %r12      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B
    cmpq    $1, %r13
    jl      .Ldone
.Ltime_loop:
    movq    %r14, %rdi
    movq    %r15, %rsi
    movq    %r12, %rdx
    call    .Lone_pass
    movq    %r15, %rdi
    movq    %r14, %rsi
    movq    %r12, %rdx
    call    .Lone_pass
    decq    %r13
    jnz     .Ltime_loop
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.Lone_pass:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rdi, %r10      # src
    movq    %rsi, %r11      # dst
    movq    %rdx, %rax
    imulq   %rdx, %rax
    shlq    $3, %rax
    movq    %rax, %rbp      # bytes / i
    movq    %rdx, %rax
    shlq    $3, %rax
    movq    %rax, %rbx      # bytes / j
    leaq    -1(%rdx), %rcx  # n-1
    movq    $1, %r14
.Li_loop:
    cmpq    %rcx, %r14
    jge     .Lpass_done
    movq    %r14, %r15
    imulq   %rbp, %r15
    movq    $1, %r13
.Lj_loop:
    cmpq    %rcx, %r13
    jge     .Li_next
    movq    %r13, %r12
    imulq   %rbx, %r12
    addq    %r15, %r12      # byte offset (i,j,0)
    movq    $1, %r8
.Lk_loop:
    cmpq    %rcx, %r8
    jge     .Lj_next
    movq    %r8, %rax
    shlq    $3, %rax
    addq    %r12, %rax      # offset (i,j,k)
    movq    %r10, %rsi
    addq    %rax, %rsi      # ptr to center
    movsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm1    # 4c
    movsd   (%rsi), %xmm2
    addsd   %xmm2, %xmm2    # 2c
    addsd   %xmm2, %xmm1    # 6c
    # sum neighbours
    movsd   -8(%rsi), %xmm0
    addsd   8(%rsi), %xmm0
    movsd   -8(%rbx,%rsi), %xmm2
    addsd   (%rbx,%rsi), %xmm2
    addsd   %xmm2, %xmm0
    movsd   -8(%rbp,%rsi), %xmm2
    addsd   (%rbp,%rsi), %xmm2
    addsd   %xmm2, %xmm0
    subsd   %xmm1, %xmm0    # second diff sum
    mulsd   .Lc0125(%rip), %xmm0
    addsd   (%rsi), %xmm0   # result = center + 0.125*sdsum
    movq    %r11, %rdi
    addq    %rax, %rdi
    movsd   %xmm0, (%rdi)
    incq    %r8
    jmp     .Lk_loop
.Lj_next:
    incq    %r13
    jmp     .Lj_loop
.Li_next:
    incq    %r14
    jmp     .Li_loop
.Lpass_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
