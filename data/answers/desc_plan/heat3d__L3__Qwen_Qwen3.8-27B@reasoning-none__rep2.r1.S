    .text
    .globl heat3d
    .p2align 4
    .type heat3d, @function

heat3d:
    # System V ABI:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A (double*)
    # %rcx = B (double*)
    
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp
    
    # Check for early exit
    testq   %rdi, %rdi
    jle     .Ldone
    
    testq   %rsi, %rsi
    cmpl    $3, %esi
    jl      .Ldone
    
    # Set up registers
    movq    %rdi, %rax    # tsteps (outer loop counter)
    movq    %rsi, %r8     # n
    
    # Pre-compute strides in bytes
    # n*8: n + 7n
    leaq    (%rsi, %rsi, 7), %r9   # %r9 = n * 8
    
    # n*n
    movq    %rsi, %r11
    imulq   %rsi, %r11     # %r11 = n*n (temp, will use for n*n*8)
    
    # n*n*8
    leaq    (%r11, %r11, 7), %r10  # %r10 = n*n * 8
    
    # limit = n - 2
    leaq    -2(%r8), %r12
    
    # Main time loop
.Ltime_loop:
    decq    %rax
    jl      .Ldone
    
    # Phase 1: A -> B
    # src = A (%rdx), dst = B (%rcx)
    movq    $1, %rbx        # i = 1
.Li_loop_b:
    cmpq    %rbx, %r12
    ja      .Li_loop_b_done
    
    # Calculate base offset for i: i * n*n*8
    movq    %rbx, %rax
    imulq   %r10, %rax      # %rax = i * n*n*8
    
    # Base pointers for this i
    leaq    (%rdx, %rax), %r13  # %r13 = A + i*n*n*8
    leaq    (%rcx, %rax), %r14  # %r14 = B + i*n*n*8
    
    # j loop
    movq    $1, %r11        # j = 1
.Lj_loop_b:
    cmpq    %r11, %r12
    ja      .Lj_loop_b_done
    
    # Calculate offset for j: j * n*8
    movq    %r11, %rax
    imulq   %r9, %rax       # %rax = j * n*8
    
    # Pointers for k=0
    leaq    (%r13, %rax), %r13  # %r13 = A + (i*n+j)*n*8 (A_ij0)
    leaq    (%r14, %rax), %r10  # %r10 = B + (i*n+j)*n*8 (B_ij0)
    
    # k loop
    movq    $1, %r11        # k = 1 (reusing j counter register since j is done for this iteration? No, j is still looping)
    # Wait, I need j to persist. Let's use %rax for k? No, %rax is temp.
    # Let's use %r11 for k, but I need j. 
    # Ah, I used %r11 for j. I can't use it for k.
    # Let's use %rax for k? I clobber %rax a lot.
    # Let's use %r15 for k.
    
    # Actually, let's simplify: I'll use %r15 as the k counter.
    movq    $1, %r15
.Lk_loop_b:
    cmpq    %r15, %r12
    ja      .Lk_loop_b_done
    
    # Calculate A pointer: A_ij0 + k*8
    leaq    (%r13, %r15, 8), %rax  # %rax = A + (i*n+j)*n + k
    
    # Load values
    # %xmm0 = A[k]
    # %xmm1 = A[k-1]
    # %xmm2 = A[k+1]
    # %xmm3 = A[k-n]
    # %xmm4 = A[k+n]
    # %xmm5 = A[k-n*n]
    # %xmm6 = A[k+n*n]
    
    movupd  (%rax), %xmm0
    movupd  -8(%rax), %xmm1
    movupd  8(%rax), %xmm2
    movupd  -%r9(%rax), %xmm3
    movupd  %r9(%rax), %xmm4
    movupd  -%r10(%rax), %xmm5
    movupd  %r10(%rax), %xmm6
    
    # Save A[k]
    movsd   %xmm0, %xmm7
    
    # Compute laplacian: (A[k-1] + A[k+1] + A[k-n] + A[k+n] + A[k-n*n] + A[k+n*n]) - 6*A[k]
    
    # Sum pairs
    addsd   %xmm2, %xmm1    # xmm1 = A[k-1] + A[k+1]
    addsd   %xmm4, %xmm3    # xmm3 = A[k-n] + A[k+n]
    addsd   %xmm6, %xmm5    # xmm5 = A[k-n*n] + A[k+n*n]
    
    # Total sum
    addsd   %xmm3, %xmm1    # xmm1 = sum k-dir
    addsd   %xmm5, %xmm1    # xmm1 = total sum of neighbors
    
    # Subtract 6*A[k]
    # 6.0 is in .LC0
    mulsd   .LC0(%rip), %xmm0  # xmm0 = 6 * A[k]
    subsd   %xmm0, %xmm1       # xmm1 = laplacian
    
    # Result = A[k] + 0.125 * laplacian
    # 0.125 is in .LC1
    mulsd   .LC1(%rip), %xmm1  # xmm1 = 0.125 * laplacian
    addsd   %xmm7, %xmm1       # xmm1 = A[k] + 0.125 * laplacian
    
    # Store to B
    leaq    (%r10, %r15, 8), %rax  # %rax = B + (i*n+j)*n + k
    movupd  %xmm1, (%rax)
    
    incq    %r15
    jmp     .Lk_loop_b
.Lk_loop_b_done:
    
    # Next j
    incq    %r11
    jmp     .Lj_loop_b
.Lj_loop_b_done:
    
    # Next i
    incq    %rbx
    jmp     .Li_loop_b
.Li_loop_b_done:
    
    # Phase 2: B -> A
    # src = B (%rcx), dst = A (%rdx)
    # Swap roles: src is now %rcx, dst is now %rdx
    
    movq    $1, %rbx        # i = 1
.Li_loop_a:
    cmpq    %rbx, %r12
    ja      .Li_loop_a_done
    
    # Calculate base offset for i: i * n*n*8
    movq    %rbx, %rax
    imulq   %r10, %rax      # %rax = i * n*n*8
    
    # Base pointers for this i (src is B, dst is A)
    leaq    (%rcx, %rax), %r13  # %r13 = B + i*n*n*8 (src)
    leaq    (%rdx, %rax), %r14  # %r14 = A + i*n*n*8 (dst)
    
    # j loop
    movq    $1, %r11        # j = 1
.Lj_loop_a:
    cmpq    %r11, %r12
    ja      .Lj_loop_a_done
    
    # Calculate offset for j: j * n*8
    movq    %r11, %rax
    imulq   %r9, %rax       # %rax = j * n*8
    
    # Pointers for k=0
    leaq    (%r13, %rax), %r13  # %r13 = src_ij0
    leaq    (%r14, %rax), %r10  # %r10 = dst_ij0
    
    # k loop
    movq    $1, %r15
.Lk_loop_a:
    cmpq    %r15, %r12
    ja      .Lk_loop_a_done
    
    # Calculate src pointer
    leaq    (%r13, %r15, 8), %rax  # %rax = src + (i*n+j)*n + k
    
    # Load values
    movupd  (%rax), %xmm0
    movupd  -8(%rax), %xmm1
    movupd  8(%rax), %xmm2
    movupd  -%r9(%rax), %xmm3
    movupd  %r9(%rax), %xmm4
    movupd  -%r10(%rax), %xmm5
    movupd  %r10(%rax), %xmm6
    
    # Save src[k]
    movsd   %xmm0, %xmm7
    
    # Compute laplacian
    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1
    
    mulsd   .LC0(%rip), %xmm0
    subsd   %xmm0, %xmm1
    
    mulsd   .LC1(%rip), %xmm1
    addsd   %xmm7, %xmm1
    
    # Store to dst
    leaq    (%r10, %r15, 8), %rax
    movupd  %xmm1, (%rax)
    
    incq    %r15
    jmp     .Lk_loop_a
.Lk_loop_a_done:
    
    # Next j
    incq    %r11
    jmp     .Lj_loop_a
.Lj_loop_a_done:
    
    # Next i
    incq    %rbx
    jmp     .Li_loop_a
.Li_loop_a_done:
    
    # Next timestep
    jmp     .Ltime_loop

.Ldone:
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .quad 0x4018000000000000  # 6.0
.LC1:
    .quad 0x3FC0000000000000  # 0.125

    .section .note.GNU-stack,"",@progbits
