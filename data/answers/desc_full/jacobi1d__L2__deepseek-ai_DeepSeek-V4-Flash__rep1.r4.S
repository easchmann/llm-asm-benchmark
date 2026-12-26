    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Prologue
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp            # alignment

    # tsteps = rdi, n = rsi, A = rdx, B = rcx
    mov %rdi, %r15          # tsteps
    mov %rsi, %r14          # n
    mov %rdx, %r13          # A
    mov %rcx, %r12          # B

    # Main loop over tsteps
    xor %ebx, %ebx          # step counter = 0
.Lstep_loop:
    cmp %r15, %rbx
    jge .Ldone_steps

    # ---- B update: B_i = (A_{i-1} + A_i + A_{i+1})/3 for i=1..n-2 ----
    # Interior count = n-2. Vector loop over i=1..n-3 inclusive, then scalar tail.
    mov %r14, %rax
    sub $3, %rax            # rax = n-3 (max starting i for vector loop)
    cmp $0, %rax
    jle .Lscalar_B_small    # if n <= 3, only i=1

    xor %ecx, %ecx          # i = 1 (offset from base 0)
.LB_vec_loop:
    vmovupd -8(%r13,%rcx,8), %ymm1    # A[i-1]
    vmovupd (%r13,%rcx,8), %ymm2      # A[i]
    vmovupd 8(%r13,%rcx,8), %ymm3     # A[i+1]
    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm4
    vmulpd .Lone_third(%rip), %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rcx,8)      # B[i]
    add $4, %ecx
    lea -3(%r14), %rax
    cmp %rax, %rcx
    jle .LB_vec_loop

    # Scalar tail for B (if any)
    mov %ecx, %edx          # i = ecx
.LB_scalar_tail:
    lea -1(%r14), %rax
    cmp %rax, %rdx
    jge .L_B_done
    movsd -8(%r13,%rdx,8), %xmm0
    addsd (%r13,%rdx,8), %xmm0
    addsd 8(%r13,%rdx,8), %xmm0
    mulsd .Lone_third_s(%rip), %xmm0
    movsd %xmm0, (%r12,%rdx,8)
    inc %rdx
    jmp .LB_scalar_tail
.L_B_done:
    jmp .L_skip_scalar_B

.Lscalar_B_small:
    # n == 3 only: i = 1
    movsd -8(%r13), %xmm0
    addsd (%r13), %xmm0
    addsd 8(%r13), %xmm0
    mulsd .Lone_third_s(%rip), %xmm0
    movsd %xmm0, (%r12)
.L_skip_scalar_B:

    # ---- A update: A_i = (B_{i-1} + B_i + B_{i+1})/3 for i=1..n-2 ----
    mov %r14, %rax
    sub $3, %rax
    cmp $0, %rax
    jle .Lscalar_A_small

    xor %ecx, %ecx
.LA_vec_loop:
    vmovupd -8(%r12,%rcx,8), %ymm1    # B[i-1]
    vmovupd (%r12,%rcx,8), %ymm2      # B[i]
    vmovupd 8(%r12,%rcx,8), %ymm3     # B[i+1]
    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm4
    vmulpd .Lone_third(%rip), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rcx,8)      # A[i]
    add $4, %ecx
    lea -3(%r14), %rax
    cmp %rax, %rcx
    jle .LA_vec_loop

    # Scalar tail for A
    mov %ecx, %edx
.LA_scalar_tail:
    lea -1(%r14), %rax
    cmp %rax, %rdx
    jge .L_A_done
    movsd -8(%r12,%rdx,8), %xmm0
    addsd (%r12,%rdx,8), %xmm0
    addsd 8(%r12,%rdx,8), %xmm0
    mulsd .Lone_third_s(%rip), %xmm0
    movsd %xmm0, (%r13,%rdx,8)
    inc %rdx
    jmp .LA_scalar_tail
.L_A_done:
    jmp .L_skip_scalar_A

.Lscalar_A_small:
    movsd -8(%r12), %xmm0
    addsd (%r12), %xmm0
    addsd 8(%r12), %xmm0
    mulsd .Lone_third_s(%rip), %xmm0
    movsd %xmm0, (%r13)
.L_skip_scalar_A:

    inc %rbx                # tsteps counter++
    jmp .Lstep_loop

.Ldone_steps:
    # Epilogue
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Lfunc_end:
    .size jacobi1d, .Lfunc_end - jacobi1d

    .section .rodata
    .align 32
.Lone_third:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
.Lone_third_s:
    .double 0.33333333333333333333
