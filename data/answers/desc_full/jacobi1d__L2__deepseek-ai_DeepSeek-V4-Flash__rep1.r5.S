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
    
    # Save arguments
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
    # Interior points: i ranges from 1 to n-2 inclusive
    # Vector loop handles i=1,2,3,4,... while i+1 <= n-2 (last interior point)
    # So i <= n-3 for vector loop
    
    mov %r14, %rax
    sub $3, %rax            # rax = n-3 (max starting i for vector loop)
    cmp $0, %rax
    jl .Lscalar_B_small     # if n-3 < 0 (i.e., n < 3), shouldn't happen since n>=3
    
    xor %ecx, %ecx          # i = 0, but we'll use offset
    # We start at i=1, which is offset 1*8=8 from base
    # Vector loop processes i=1,2,3,4 (4 elements per iteration)
    
    mov %rax, %rdx          # save n-3 for later comparison
    
.LB_vec_loop:
    # Process i = ecx+1, ecx+2, ecx+3, ecx+4
    # Check if ecx+4 <= n-3 (i.e., ecx <= n-7)
    lea -7(%r14), %rax      # n-7
    cmp %rax, %rcx
    jg .LB_scalar_start     # if ecx > n-7, move to scalar
    
    # Process vector of 4
    lea 8(%r13,%rcx,8), %rax   # base address for A[i] where i=ecx+1
    vmovupd -8(%rax), %ymm1    # A[i-1] = A[ecx]
    vmovupd (%rax), %ymm2      # A[i] = A[ecx+1]
    vmovupd 8(%rax), %ymm3     # A[i+1] = A[ecx+2]
    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm4
    vmulpd .Lone_third(%rip), %ymm4, %ymm4
    vmovupd %ymm4, 8(%r12,%rcx,8)   # B[i] = B[ecx+1]
    add $4, %ecx
    jmp .LB_vec_loop
    
.LB_scalar_start:
    # Scalar loop for remaining elements
    # Start from i = ecx+1
    lea 1(%rcx), %edx       # i = ecx+1
    lea -1(%r14), %rax      # n-1
    cmp %rax, %rdx          # check if i >= n-1
    jge .L_B_done
    
.LB_scalar_tail:
    # Process B[i] for i = edx
    movsd -8(%r13,%rdx,8), %xmm0   # A[i-1]
    addsd (%r13,%rdx,8), %xmm0      # + A[i]
    addsd 8(%r13,%rdx,8), %xmm0     # + A[i+1]
    mulsd .Lone_third_s(%rip), %xmm0
    movsd %xmm0, (%r12,%rdx,8)      # B[i]
    inc %rdx
    lea -1(%r14), %rax
    cmp %rax, %rdx
    jl .LB_scalar_tail
    jmp .L_B_done
    
.Lscalar_B_small:
    # n is small (n=3 or n=4), just do scalar
    mov $1, %edx            # i = 1
    lea -1(%r14), %rax
    cmp %rax, %rdx
    jge .L_B_done
    
.LB_scalar_tail_small:
    movsd -8(%r13,%rdx,8), %xmm0   # A[i-1]
    addsd (%r13,%rdx,8), %xmm0      # + A[i]
    addsd 8(%r13,%rdx,8), %xmm0     # + A[i+1]
    mulsd .Lone_third_s(%rip), %xmm0
    movsd %xmm0, (%r12,%rdx,8)      # B[i]
    inc %rdx
    lea -1(%r14), %rax
    cmp %rax, %rdx
    jl .LB_scalar_tail_small
    
.L_B_done:
    
    # ---- A update: A_i = (B_{i-1} + B_i + B_{i+1})/3 for i=1..n-2 ----
    mov %r14, %rax
    sub $3, %rax            # rax = n-3
    cmp $0, %rax
    jl .Lscalar_A_small
    
    xor %ecx, %ecx          # i = 0
    
.LA_vec_loop:
    # Process i = ecx+1, ecx+2, ecx+3, ecx+4
    lea -7(%r14), %rax      # n-7
    cmp %rax, %rcx
    jg .LA_scalar_start
    
    lea 8(%r12,%rcx,8), %rax   # base address for B[i] where i=ecx+1
    vmovupd -8(%rax), %ymm1    # B[i-1] = B[ecx]
    vmovupd (%rax), %ymm2      # B[i] = B[ecx+1]
    vmovupd 8(%rax), %ymm3     # B[i+1] = B[ecx+2]
    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm4
    vmulpd .Lone_third(%rip), %ymm4, %ymm4
    vmovupd %ymm4, 8(%r13,%rcx,8)   # A[i] = A[ecx+1]
    add $4, %ecx
    jmp .LA_vec_loop
    
.LA_scalar_start:
    lea 1(%rcx), %edx       # i = ecx+1
    lea -1(%r14), %rax
    cmp %rax, %rdx
    jge .L_A_done
    
.LA_scalar_tail:
    movsd -8(%r12,%rdx,8), %xmm0   # B[i-1]
    addsd (%r12,%rdx,8), %xmm0      # + B[i]
    addsd 8(%r12,%rdx,8), %xmm0     # + B[i+1]
    mulsd .Lone_third_s(%rip), %xmm0
    movsd %xmm0, (%r13,%rdx,8)      # A[i]
    inc %rdx
    lea -1(%r14), %rax
    cmp %rax, %rdx
    jl .LA_scalar_tail
    jmp .L_A_done
    
.Lscalar_A_small:
    mov $1, %edx
    lea -1(%r14), %rax
    cmp %rax, %rdx
    jge .L_A_done
    
.LA_scalar_tail_small:
    movsd -8(%r12,%rdx,8), %xmm0   # B[i-1]
    addsd (%r12,%rdx,8), %xmm0      # + B[i]
    addsd 8(%r12,%rdx,8), %xmm0     # + B[i+1]
    mulsd .Lone_third_s(%rip), %xmm0
    movsd %xmm0, (%r13,%rdx,8)      # A[i]
    inc %rdx
    lea -1(%r14), %rax
    cmp %rax, %rdx
    jl .LA_scalar_tail_small
    
.L_A_done:
    
    inc %rbx                # tsteps counter++
    jmp .Lstep_loop

.Ldone_steps:
    # Epilogue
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
