.globl gesummv
.text

gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    
    # Save alpha and beta to stack (they're in xmm0 and xmm1 at entry)
    subq $32, %rsp
    movsd %xmm0, 0(%rsp)    # save alpha
    movsd %xmm1, 8(%rsp)    # save beta
    
    # Load arguments
    movq %rdi, %rbx          # rbx = n
    movq %rcx, %r13          # r13 = A pointer
    movq %r8, %r14           # r14 = B pointer
    movq %r9, %r15           # r15 = tmp pointer
    
    # Load stack args: x and y are at [rsp+48] and [rsp+56]
    # After 6 pushes (48 bytes) + 32 bytes sub = 80 bytes to original stack
    # original stack: [rsp+80] = return addr, [rsp+88] = x, [rsp+96] = y
    # after our subq: [rsp+80-80+8] = [rsp+8] = x, [rsp+16] = y
    movq 8(%rsp), %r12       # r12 = x pointer (at [rsp+8])
    movq 16(%rsp), %rbp      # rbp = y pointer (at [rsp+16])
    
    # Check n == 0, return if so
    testq %rbx, %rbx
    jz .done
    
    # Reload alpha and beta
    movsd 0(%rsp), %xmm8     # xmm8 = alpha
    movsd 8(%rsp), %xmm9     # xmm9 = beta
    
    # We have: rbx=n, r13=A, r14=B, r15=tmp, r12=x, rbp=y
    
    # Outer loop: i = 0 .. n-1
    xorl %eax, %eax          # i = 0 (use rax as i)
    
.Louter:
    cmpq %rbx, %rax
    jge .done
    
    # Compute row offset: i*n*8
    movq %rbx, %rcx          # rcx = n
    imulq %rax, %rcx         # rcx = i*n
    shlq $3, %rcx            # rcx = i*n*8 (byte offset)
    
    # A_row = A + offset
    leaq (%r13,%rcx), %rsi    # rsi = A + offset
    # B_row = B + offset
    leaq (%r14,%rcx), %rdi    # rdi = B + offset
    
    # Initialize accumulators for this row
    vxorpd %ymm6, %ymm6, %ymm6   # tmp_sum vector (for A)
    vxorpd %ymm7, %ymm7, %ymm7   # y_sum vector (for B)
    
    # Inner loop: j = 0 .. n-1 (vector part for multiples of 4)
    movq %rbx, %rdx
    andq $-4, %rdx            # rdx = n - (n%4)
    xorl %r8d, %r8d           # j = 0
    
.Linner_vec:
    cmpq %rdx, %r8
    jge .after_vec
    
    # Load A[i][j..j+3]
    vmovupd (%rsi,%r8,8), %ymm3
    # Load B[i][j..j+3]
    vmovupd (%rdi,%r8,8), %ymm4
    # Load x[j..j+3]
    vmovupd (%r12,%r8,8), %ymm5
    
    # tmp_sum += A * x
    vfmadd231pd %ymm5, %ymm3, %ymm6
    # y_sum += B * x
    vfmadd231pd %ymm5, %ymm4, %ymm7
    
    addq $4, %r8
    jmp .Linner_vec
    
.after_vec:
    # Reduce ymm6 and ymm7 to scalars
    vextractf128 $1, %ymm6, %xmm2
    vaddpd %xmm2, %xmm6, %xmm6
    vextractf128 $1, %ymm7, %xmm2
    vaddpd %xmm2, %xmm7, %xmm7
    # Now xmm6 has [sum0, sum1], xmm7 has [sum0, sum1]
    vmovhlps %xmm6, %xmm6, %xmm2
    vaddsd %xmm2, %xmm6, %xmm6   # xmm6[0] = tmp_sum
    vmovhlps %xmm7, %xmm7, %xmm2
    vaddsd %xmm2, %xmm7, %xmm7   # xmm7[0] = y_sum
    
    # Scalar tail (remaining up to 3 elements)
    movq %rdx, %r8
.Linner_tail:
    cmpq %rbx, %r8
    jge .row_done
    
    # Load single elements
    movsd (%rsi,%r8,8), %xmm0
    movsd (%rdi,%r8,8), %xmm1
    movsd (%r12,%r8,8), %xmm2
    
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm6
    addsd %xmm1, %xmm7
    
    incq %r8
    jmp .Linner_tail
    
.row_done:
    # At this point:
    #   xmm6[0] = tmp_sum = Σ A[i][j]*x[j]
    #   xmm7[0] = y_sum   = Σ B[i][j]*x[j]
    
    # Store tmp[i]
    movq %r15, %rcx
    movq %rax, %rdx
    shlq $3, %rdx
    addq %rdx, %rcx
    movsd %xmm6, (%rcx)
    
    # Compute alpha*tmp_sum + beta*y_sum
    mulsd %xmm8, %xmm6      # alpha*tmp_sum
    mulsd %xmm9, %xmm7      # beta*y_sum
    addsd %xmm6, %xmm7      # result in xmm7[0]
    
    # Store y[i]
    movq %rbp, %rcx
    addq %rdx, %rcx
    movsd %xmm7, (%rcx)
    
    # Next i
    incq %rax
    jmp .Louter
    
.done:
    # Restore stack and callee-saved registers
    addq $32, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
