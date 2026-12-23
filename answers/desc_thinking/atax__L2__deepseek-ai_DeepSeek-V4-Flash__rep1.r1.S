# atax.S — y = A^T (A x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)

    .text
    .globl atax
    .type atax, @function

atax:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   rdx = A (double*)
    #   rcx = x (double*)
    #   r8  = y (double*)
    #   r9  = tmp (double*)

    push   %rbp
    movq   %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    subq   $8, %rsp          # alignment

    # Save arguments
    movq   %rdi, %r12        # m
    movq   %rsi, %r13        # n
    movq   %rdx, %r14        # A
    movq   %rcx, %r15        # x
    movq   %r8,  %rbx        # y
    movq   %r9,  %r10        # tmp

    # --- Step 1: tmp = A * x  (m elements) ---
    xorl   %r11d, %r11d      # i = 0
.Ltmp_loop:
    cmpq   %r12, %r11
    jge    .Ltmp_done

    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0.0
    
    # Compute row pointer: A + i*n
    movq   %r14, %rdx
    movq   %r11, %rax
    imulq  %r13, %rax
    leaq   (%rdx,%rax,8), %rdx
    
    movq   %r15, %rsi            # x pointer
    movq   %r13, %rax            # n remaining elements
    
    # Process 4 elements at a time
.Ldot_loop:
    cmpq   $4, %rax
    jl     .Ldot_tail
    
    vmovupd (%rdx), %ymm1
    vmovupd (%rsi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    
    addq   $32, %rdx
    addq   $32, %rsi
    subq   $4, %rax
    jmp    .Ldot_loop
    
.Ldot_tail:
    testq  %rax, %rax
    je     .Ldot_done
    
    vmovsd (%rdx), %xmm1
    vmovsd (%rsi), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    
    addq   $8, %rdx
    addq   $8, %rsi
    decq   %rax
    jmp    .Ldot_tail
    
.Ldot_done:
    # Horizontal sum of ymm0 -> store to tmp[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%r11,8)
    
    incq   %r11
    jmp    .Ltmp_loop

.Ltmp_done:

    # --- Step 2: y = A^T * tmp  (n elements) ---
    xorl   %r11d, %r11d      # j = 0 (output index)
.Ly_loop:
    cmpq   %r13, %r11
    jge    .Ly_done

    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0
    
    # For each i: sum += A[i*n+j] * tmp[i]
    movq   %r14, %rdx
    movq   %r10, %rsi            # tmp pointer
    xorl   %ecx, %ecx            # i = 0

.LT_loop:
    cmpq   %r12, %rcx
    jge    .LT_end

    # compute index i*n+j
    movq   %rcx, %rax
    imulq  %r13, %rax
    addq   %r11, %rax
    leaq   (%rdx,%rax,8), %rdi   # &A[i*n+j]

    vmovsd (%rdi), %xmm1         # A[i][j]
    vmovsd (%rsi,%rcx,8), %xmm2  # tmp[i]
    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq   %rcx
    jmp    .LT_loop

.LT_end:
    vmovsd %xmm0, (%rbx,%r11,8)  # y[j] = sum
    incq   %r11
    jmp    .Ly_loop

.Ly_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
