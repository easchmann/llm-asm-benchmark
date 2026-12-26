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
    # We'll process 4 doubles at a time (AVX2), but need to handle n-2 size.
    # Interior count = n-2. Let's compute vector loop over i=1..n-3? Actually
    # we need up to i = n-2 inclusive. Best to iterate i from 1 to n-3 inclusive
    # with vector loop (since need A[i+1]), then handle maybe tail scalar.
    mov %r14, %rax
    sub $3, %rax            # rax = n-3 (max starting i for vector loop)
    cmp $0, %rax
    jle .Lscalar_B          # if n-3 <= 0, scalar only

    xor %ecx, %ecx          # i = 1 (offset from base 0)
    # We'll use offset addressing: A+i*8, B+i*8
.LB_vec_loop:
    # Load A[i-1], A[i], A[i+1] as vectors
    vmovupd -8(%r13,%rcx,8), %ymm0    # A[i-1]..A[i+2]? but we want 4 elements
    # Actually better: load 4 elements from A[i-1], A[i], A[i+1] separately using unaligned
    vmovupd -8(%r13,%rcx,8), %ymm1    # A[i-1] (4 elems starting at i-1)
    vmovupd (%r13,%rcx,8), %ymm2      # A[i]
    vmovupd 8(%r13,%rcx,8), %ymm3     # A[i+1]
    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm4
    vmulpd %ymm0, %ymm0, %ymm0        # dummy, we just need 1/3 multiplier
    # Better: use a constant 1/3
    vmovapd .Lone_third(%rip), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rcx,8)      # B[i]
    # Now for next iteration: i += 4
    add $4, %ecx
    # Check i <= n-3?
    lea -3(%r14), %rax
    cmp %rax, %rcx
    jle .LB_vec_loop
    # After loop, i is at least n-2? Actually we may have overshoot. Need scalar tail from current i.

    # Scalar tail for B update (if any)
    mov %ecx, %edx          # i = ecx
.LB_scalar_tail:
    cmp %r14, %rdx
    jge .L_B_done           # if i >= n-1, done
    # Actually interior is i<=n-2. So if i >= n-1, stop
    lea -1(%r14), %rax
    cmp %rax, %rdx
    jge .L_B_done
    # Compute B[i]
    movsd -8(%r13,%rdx,8), %xmm0
    addsd (%r13,%rdx,8), %xmm0
    addsd 8(%r13,%rdx,8), %xmm0
    movsd .Lone_third_s(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r12,%rdx,8)
    inc %rdx
    jmp .LB_scalar_tail
.LB_done:

    # ---- A update: A_i = (B_{i-1} + B_i + B_{i+1})/3 for i=1..n-2 ----
    # Similar loop, but source B, dest A
    mov %r14, %rax
    sub $3, %rax
    cmp $0, %rax
    jle .Lscalar_A

    xor %ecx, %ecx          # i=1
.LA_vec_loop:
    vmovupd -8(%r12,%rcx,8), %ymm1    # B[i-1]
    vmovupd (%r12,%rcx,8), %ymm2      # B[i]
    vmovupd 8(%r12,%rcx,8), %ymm3     # B[i+1]
    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm4
    vmovapd .Lone_third(%rip), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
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
    movsd .Lone_third_s(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r13,%rdx,8)
    inc %rdx
    jmp .LA_scalar_tail
.L_A_done:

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

    .section .rodata
    .align 32
.Lone_third:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
.Lone_third_s:
    .double 0.33333333333333333333

    .size jacobi1d, .-jacobi1d
