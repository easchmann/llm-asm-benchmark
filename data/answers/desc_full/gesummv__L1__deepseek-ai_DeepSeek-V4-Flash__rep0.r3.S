.text
.globl gesummv
gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # After 6 pushes: rsp = original_rsp - 48
    # Stack args at: rsp+56 = x, rsp+64 = y
    mov %rdi, %r15          # n
    mov 56(%rsp), %r12      # x
    mov 64(%rsp), %r13      # y
    
    # Allocate space for alpha/beta and align stack to 16 bytes
    subq $32, %rsp          # 32 bytes = 16 for alignment + 16 for storage
    vmovsd %xmm0, 16(%rsp)  # save alpha
    vmovsd %xmm1, 24(%rsp)  # save beta
    
    # Outer loop
    xorl %ebx, %ebx         # i = 0
.Lrow_loop:
    cmpq %r15, %rbx
    jge .Ldone
    
    # Compute row offsets
    movq %rbx, %rax
    imulq %r15, %rax        # i*n
    leaq (%rcx,%rax,8), %r10 # A_row
    leaq (%r8,%rax,8), %r11  # B_row
    
    # Initialize accumulators
    vxorpd %ymm0, %ymm0, %ymm0   # tmp_acc = 0
    vxorpd %ymm1, %ymm1, %ymm1   # y_acc = 0
    
    # Inner loop over j
    xorl %edx, %edx         # j = 0
.Linner:
    cmpq %r15, %rdx
    jge .Linner_done
    
    # Check if we can do 4 elements at once
    movq %rdx, %rax
    addq $4, %rax
    cmpq %r15, %rax
    jg .Lscalar
    
    # Vector part: 4 elements
    vmovupd (%r10,%rdx,8), %ymm2   # A[i][j..j+3]
    vmovupd (%r11,%rdx,8), %ymm3   # B[i][j..j+3]
    vmovupd (%r12,%rdx,8), %ymm4   # x[j..j+3]
    
    vfmadd231pd %ymm2, %ymm4, %ymm0
    vfmadd231pd %ymm3, %ymm4, %ymm1
    
    addq $4, %rdx
    jmp .Linner
    
.Lscalar:
    # Scalar loop for remaining elements
    movq %rdx, %rax
.Lscalar_loop:
    cmpq %r15, %rax
    jge .Linner_done
    
    vmovsd (%r10,%rax,8), %xmm2
    vmovsd (%r11,%rax,8), %xmm3
    vmovsd (%r12,%rax,8), %xmm4
    
    vfmadd231sd %xmm2, %xmm4, %xmm0
    vfmadd231sd %xmm3, %xmm4, %xmm1
    
    incq %rax
    jmp .Lscalar_loop
    
.Linner_done:
    # Reduce accumulators
    # For ymm0 (tmp): sum all 4 lanes
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    
    # For ymm1 (y): sum all 4 lanes
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    
    # Store tmp[i]
    vmovsd %xmm0, (%r9,%rbx,8)
    
    # Load alpha and beta
    vmovsd 16(%rsp), %xmm8   # alpha
    vmovsd 24(%rsp), %xmm9   # beta
    
    # y = alpha * tmp + beta * y_acc
    vmulsd %xmm8, %xmm0, %xmm0
    vmulsd %xmm9, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    # Store y[i]
    vmovsd %xmm0, (%r13,%rbx,8)
    
    incq %rbx
    jmp .Lrow_loop
    
.Ldone:
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
