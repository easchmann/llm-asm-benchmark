.text
.globl jacobi1d
.type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V ABI:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

jacobi1d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $256, %rsp
    
    # Save xmm0-xmm15
    movapd  %xmm0,  0(%rsp)
    movapd  %xmm1,  16(%rsp)
    movapd  %xmm2,  32(%rsp)
    movapd  %xmm3,  48(%rsp)
    movapd  %xmm4,  64(%rsp)
    movapd  %xmm5,  80(%rsp)
    movapd  %xmm6,  96(%rsp)
    movapd  %xmm7, 112(%rsp)
    movapd  %xmm8, 128(%rsp)
    movapd  %xmm9, 144(%rsp)
    movapd  %xmm10, 160(%rsp)
    movapd  %xmm11, 176(%rsp)
    movapd  %xmm12, 192(%rsp)
    movapd  %xmm13, 208(%rsp)
    movapd  %xmm14, 224(%rsp)
    movapd  %xmm15, 240(%rsp)
    
    # Save arguments to callee-saved registers
    movq    %rdi, %r15      # tsteps
    movq    %rsi, %r12      # n
    movq    %rdx, %r13      # A
    movq    %rcx, %r14      # B
    
    # Outer loop: tsteps iterations
    .Louter_loop:
        testq   %r15, %r15
        je      .Ldone
        
        # Step 1: For i = 1 to n-2, B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
        movq    $1, %r8
        .Lstep1_loop:
            # Check if i >= n-1 (i.e., i > n-2)
            leaq    -1(%r12), %r9
            cmpq    %r9, %r8
            jge     .Lstep1_done
            
            # Compute offset in bytes: i * 8
            # A[i-1] at A + (i-1)*8, A[i] at A + i*8, A[i+1] at A + (i+1)*8
            movq    %r8, %rax
            imulq   $8, %rax            # rax = i * 8
            
            movsd   -8(%r13,%rax), %xmm0   # A[i-1]
            movsd   (%r13,%rax), %xmm1     # A[i]
            movsd   8(%r13,%rax), %xmm2    # A[i+1]
            
            addsd   %xmm1, %xmm0            # A[i-1] + A[i]
            addsd   %xmm2, %xmm0            # A[i-1] + A[i] + A[i+1]
            
            # Divide by 3.0
            # 3.0 as double = 0x4008000000000000
            movq    $0x4008000000000000, %rax
            movq    %rax, %xmm3
            divsd   %xmm3, %xmm0
            
            movsd   %xmm0, (%r14,%rax)     # B[i]
            
            incq    %r8
            jmp     .Lstep1_loop
        .Lstep1_done:
        
        # Step 2: For i = 1 to n-2, A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
        movq    $1, %r8
        .Lstep2_loop:
            leaq    -1(%r12), %r9
            cmpq    %r9, %r8
            jge     .Lstep2_done
            
            movq    %r8, %rax
            imulq   $8, %rax            # rax = i * 8
            
            movsd   -8(%r14,%rax), %xmm0   # B[i-1]
            movsd   (%r14,%rax), %xmm1     # B[i]
            movsd   8(%r14,%rax), %xmm2    # B[i+1]
            
            addsd   %xmm1, %xmm0
            addsd   %xmm2, %xmm0
            
            movq    $0x4008000000000000, %rax
            movq    %rax, %xmm3
            divsd   %xmm3, %xmm0
            
            movsd   %xmm0, (%r13,%rax)     # A[i]
            
            incq    %r8
            jmp     .Lstep2_loop
        .Lstep2_done:
        
        decq    %r15
        jmp     .Louter_loop
    .Ldone:
    
    # Restore xmm registers
    movapd  0(%rsp),  %xmm0
    movapd  16(%rsp), %xmm1
    movapd  32(%rsp), %xmm2
    movapd  48(%rsp), %xmm3
    movapd  64(%rsp), %xmm4
    movapd  80(%rsp), %xmm5
    movapd  96(%rsp), %xmm6
    movapd  112(%rsp), %xmm7
    movapd  128(%rsp), %xmm8
    movapd  144(%rsp), %xmm9
    movapd  160(%rsp), %xmm10
    movapd  176(%rsp), %xmm11
    movapd  192(%rsp), %xmm12
    movapd  208(%rsp), %xmm13
    movapd  224(%rsp), %xmm14
    movapd  240(%rsp), %xmm15
    
    addq    $256, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
