    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Arguments (System V):
    # rdi = n (long), xmm0 = alpha (double), xmm1 = beta (double)
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    
    # Stack offsets after pushes: 
    # rbp+16 = return address, rbp+24 = nothing (aligned)
    # We have 5 pushes + rbp = 6*8 = 48 bytes, plus return address = 56 bytes total from rbp
    # So original stack args would be at rbp+56 and rbp+64, but none needed here
    
    # Move pointers to proper registers
    movq    %rsi, %r10          # r10 = A
    movq    %rdx, %r11          # r11 = B
    movq    %rcx, %r12          # r12 = tmp
    movq    %r8, %r13           # r13 = x
    movq    %r9, %r14           # r14 = y
    
    # Keep alpha in xmm8, beta in xmm9
    movsd   %xmm0, %xmm8
    movsd   %xmm1, %xmm9
    
    # r15d = n (as 32-bit for indexing)
    movl    %edi, %r15d
    
    # First, zero out tmp array
    xorl    %eax, %eax
.Lzero_loop:
    cmpl    %r15d, %eax
    jge     .Lzero_done
    movq    $0, (%r12,%rax,8)
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:
    
    # Compute tmp = A * x
    xorl    %ebx, %ebx          # i = 0
.Louter_loop:
    cmpl    %r15d, %ebx
    jge     .Louter_done
    
    # Compute row offset for i: (i * n) * 8
    movl    %ebx, %eax
    imull   %r15d, %eax         # eax = i*n
    shlq    $3, %rax            # multiply by 8
    
    # Compute sum for tmp[i] = alpha * sum(A[i][j]*x[j])
    xorpd   %xmm0, %xmm0        # sum = 0.0
    xorl    %ecx, %ecx          # j = 0
.Linner_loop_A:
    cmpl    %r15d, %ecx
    jge     .Lin_done_A
    
    # Load A[i*n+j] and x[j]
    movq    %rax, %rdx
    movl    %ecx, %esi
    shlq    $3, %rsi
    addq    %rsi, %rdx          # offset for A[i*n+j]
    movsd   (%r10,%rdx), %xmm1  # A[i][j]
    movsd   (%r13,%rcx,8), %xmm2 # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Linner_loop_A
.Lin_done_A:
    mulsd   %xmm8, %xmm0        # alpha * sum
    movsd   %xmm0, (%r12,%rbx,8) # tmp[i] = result
    
    incq    %rbx
    jmp     .Louter_loop
.Louter_done:
    
    # Now compute y = beta * (B*x) + tmp (which has alpha*A*x)
    xorl    %ebx, %ebx          # i = 0
.Louter2_loop:
    cmpl    %r15d, %ebx
    jge     .Louter2_done
    
    # Compute row offset for i
    movl    %ebx, %eax
    imull   %r15d, %eax
    shlq    $3, %rax
    
    # Compute sum for B*x
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx          # j = 0
.Linner_loop_B:
    cmpl    %r15d, %ecx
    jge     .Lin_done_B
    
    # Load B[i*n+j] and x[j]
    movq    %rax, %rdx
    movl    %ecx, %esi
    shlq    $3, %rsi
    addq    %rsi, %rdx
    movsd   (%r11,%rdx), %xmm1  # B[i][j]
    movsd   (%r13,%rcx,8), %xmm2 # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Linner_loop_B
.Lin_done_B:
    mulsd   %xmm9, %xmm0        # beta * sum
    addsd   (%r12,%rbx,8), %xmm0 # + tmp[i]
    movsd   %xmm0, (%r14,%rbx,8) # y[i] = result
    
    incq    %rbx
    jmp     .Louter2_loop
.Louter2_done:
    
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gesummv, .-gesummv
