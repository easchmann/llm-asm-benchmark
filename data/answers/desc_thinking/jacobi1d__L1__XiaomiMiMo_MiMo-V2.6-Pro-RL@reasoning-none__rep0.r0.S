        .text
        .globl jacobi1d
        .type jacobi1d, @function
jacobi1d:
        // Arguments:
        // rdi = tsteps
        // rsi = n
        // rdx = A
        // rcx = B

        // Handle boundary case where n < 3
        cmp     $3, %rsi
        jl      .Ldone

        vmovsd  .Lone_third(%rip), %xmm0
        vbroadcastsd %xmm0, %ymm0        // ymm0: divisor = 1/3 broadcasted
        
        // We need to do tsteps iterations
        cmp     $0, %rdi
        jle     .Ldone

.Ltsteps_loop:
        // tstep counter in rdi
        // --- Pass 1: Update B from A ---
        
        // Process interior elements 1 to n-2
        lea     1(%rsi), %rax            // Calculate loop limit for B graph (i < n-1)
        dec     %rax                     // -> rax = n-1
        
        mov     $1, %r8                  // vector loop variable (element index)
        
        // Calculate number of vectorizable elements
        mov     %rax, %r9                // r9 = n-1
        sub     %r8, %r9                 // r9 = n-2
        cmp     $4, %r9
        jl      .Lpass1_scalar

        // Vectorized Pass 1
.Lpass1_vec_loop:
        // Load A[i-1]
        vmovupd -8(%rdx, %r8, 8), %ymm1
        // Load A[i]
        vmovupd (%rdx, %r8, 8), %ymm2
        // Load A[i+1]
        vmovupd 8(%rdx, %r8, 8), %ymm3
        
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        
        // Store to B[i]
        vmovupd %ymm1, (%rcx, %r8, 8)
        
        add     $4, %r8
        lea     4(%r8), %r10             // r10 = r8 + 4 (next index)
        cmp     %rax, %r10               // Check if next 4 elements fit (end < n-1)
        jle     .Lpass1_vec_loop
        
        cmp     %rax, %r8                // Check if all done
        jge     .Lpass1_end

.Lpass1_scalar:
        // Scalar Pass 1
.Lpass1_scalar_loop:
        // Load A[i-1]
        movsd   -8(%rdx, %r8, 8), %xmm1
        // Add A[i]
        addsd   (%rdx, %r8, 8), %xmm1
        // Add A[i+1]
        addsd   8(%rdx, %r8, 8), %xmm1
        // Divide by 3
        mulsd   %xmm0, %xmm1
        // Store to B[i]
        movsd   %xmm1, (%rcx, %r8, 8)
        
        inc     %r8
        cmp     %rax, %r8                // r8 < n-1
        jl      .Lpass1_scalar_loop

.Lpass1_end:
        
        // --- Pass 2: Update A from B ---
        
        // Interior elements 1 to n-2 (limit n-1)
        mov     $1, %r8
        
        // Calculate vector count
        mov     %rax, %r9
        sub     %r8, %r9
        cmp     $4, %r9
        jl      .Lpass2_scalar

        // Vectorized Pass 2
.Lpass2_vec_loop:
        vmovupd -8(%rcx, %r8, 8), %ymm1
        vmovupd (%rcx, %r8, 8), %ymm2
        vmovupd 8(%rcx, %r8, 8), %ymm3
        
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        
        vmovupd %ymm1, (%rdx, %r8, 8)
        
        add     $4, %r8
        lea     4(%r8), %r10
        cmp     %rax, %r10
        jle     .Lpass2_vec_loop
        
        cmp     %rax, %r8
        jge     .Lpass2_end

.Lpass2_scalar:
        // Scalar Pass 2
.Lpass2_scalar_loop:
        movsd   -8(%rcx, %r8, 8), %xmm1
        addsd   (%rcx, %r8, 8), %xmm1
        addsd   8(%rcx, %r8, 8), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdx, %r8, 8)
        
        inc     %r8
        cmp     %rax, %r8
        jl      .Lpass2_scalar_loop

.Lpass2_end:
        dec     %rdi
        jnz     .Ltsteps_loop

        vzeroupper

.Ldone:
        ret

        .section .rodata
        .align 32
.Lone_third:
        .double 0.3333333333333333
