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

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           # align stack to 16 bytes

    movq    %rdi, %r12         # r12 = m
    movq    %rsi, %r13         # r13 = n
    movq    %rdx, %r14         # r14 = A
    movq    %rcx, %r15         # r15 = x
    movq    %r8, %rbx          # rbx = y
    movq    %r9, %r10          # r10 = tmp

    # First loop: for (j = 0; j < n; j++) y[j] = 0.0;
    xorl    %eax, %eax
.Lzero_y:
    cmpq    %r13, %rax
    jge     .Lzero_y_done
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rax,8)
    incq    %rax
    jmp     .Lzero_y
.Lzero_y_done:

    # Main loop over i from 0 to m-1
    xorl    %r11d, %r11d       # r11d = i
.Lloop_i:
    cmpq    %r12, %r11
    jge     .Ldone

    # Compute tmp[i] = sum_{j} A[i*n+j] * x[j]
    vxorpd  %xmm0, %xmm0, %xmm0   # acc = 0.0
    xorl    %eax, %eax             # j = 0
    
    # Use different registers for inner loop to avoid conflicts
    movq    %r11, %rdx
    imulq   %r13, %rdx            # rdx = i*n
    leaq    (%r14,%rdx,8), %r8    # r8 = pointer to A[i][0] (safe, we saved y in rbx)
    movq    %r15, %r9             # r9 = pointer to x (safe, we saved tmp in r10)

.Laccum_single:
    cmpq    %r13, %rax
    jge     .Laccum_done
    movsd   (%r8,%rax,8), %xmm1
    movsd   (%r9,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Laccum_single

.Laccum_done:
    vmovsd  %xmm0, (%r10,%r11,8)   # tmp[i] = result

    # Now update y[j] += A[i*n+j] * tmp[i]
    vmovsd  (%r10,%r11,8), %xmm0   # tmp[i]
    
    xorl    %eax, %eax             # j = 0
    movq    %r11, %rdx
    imulq   %r13, %rdx            # rdx = i*n
    leaq    (%r14,%rdx,8), %r8    # r8 = pointer to A[i][0]
    movq    %rbx, %r9             # r9 = pointer to y

.Lupdate_single:
    cmpq    %r13, %rax
    jge     .Lupdate_done
    movsd   (%r8,%rax,8), %xmm1    # A[i][j]
    mulsd   %xmm0, %xmm1           # A[i][j] * tmp[i]
    movsd   (%r9,%rax,8), %xmm2    # y[j]
    addsd   %xmm1, %xmm2           # y[j] + A[i][j]*tmp[i]
    movsd   %xmm2, (%r9,%rax,8)    # store back
    incq    %rax
    jmp     .Lupdate_single

.Lupdate_done:
    incq    %r11
    jmp     .Lloop_i

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
