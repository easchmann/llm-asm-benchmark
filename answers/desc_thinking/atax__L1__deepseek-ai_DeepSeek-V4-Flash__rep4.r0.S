    .text
    .globl atax
    .type atax, @function

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp

    # Zero out y[0..n-1]
    xor    %eax, %eax
    test   %rsi, %rsi
    jle    .Lzero_done
.Lzero_loop:
    movsd  %xmm0, (%r8,%rax,8)
    inc    %rax
    cmp    %rsi, %rax
    jl     .Lzero_loop
.Lzero_done:

    # Outer loop over rows i = 0 .. m-1
    xor    %r15, %r15          # i = 0
.Lrow_loop:
    cmp    %rdi, %r15
    jge    .Ldone

    # tmp[i] = sum_j A[i][j] * x[j]
    # Compute row pointer: A + i*n
    mov    %rsi, %r10
    imul   %r15, %r10
    lea    (%rdx,%r10,8), %r11   # row_ptr = A + i*n*8

    xor    %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0.0
    xor    %r12, %r12            # j = 0
    mov    %rsi, %r13
    and    $-8, %r13              # n - (n mod 8)
    test   %r13, %r13
    jle    .Lremaining

.Lvector_loop:
    vmovupd (%r11,%r12,8), %ymm1
    vmovupd (%rcx,%r12,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $8, %r12
    cmp     %r13, %r12
    jl      .Lvector_loop

    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovddup %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r15,8)   # store tmp[i]

    # After vector part, handle remainder (j >= r13)
    mov    %r13, %r12
    jmp    .Lscalar_loop
.Lremaining:
    xor    %r12, %r12
.Lscalar_loop:
    cmp    %rsi, %r12
    jge    .Ltmp_done
    movsd  (%r11,%r12,8), %xmm1
    mulsd  (%rcx,%r12,8), %xmm1
    addsd  %xmm1, %xmm0
    inc    %r12
    jmp    .Lscalar_loop
.Ltmp_done:
    movsd  %xmm0, (%r9,%r15,8)   # store tmp[i]

    # Update y[j] += A[i][j] * tmp[i]
    movsd  (%r9,%r15,8), %xmm4   # tmp[i]
    vbroadcastsd %xmm4, %ymm4

    xor    %r12, %r12
    mov    %rsi, %r13
    and    $-8, %r13
    test   %r13, %r13
    jle    .Lupdate_remaining

.Lupdate_vector:
    vmovupd (%r11,%r12,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm6
    vmovupd (%r8,%r12,8), %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r8,%r12,8)
    add     $8, %r12
    cmp     %r13, %r12
    jl      .Lupdate_vector

.Lupdate_remaining:
    cmp    %rsi, %r12
    jge    .Lrow_done
.Lupdate_scalar:
    movsd  (%r11,%r12,8), %xmm1
    mulsd  %xmm4, %xmm1
    addsd  (%r8,%r12,8), %xmm1
    movsd  %xmm1, (%r8,%r12,8)
    inc    %r12
    cmp    %rsi, %r12
    jl     .Lupdate_scalar

.Lrow_done:
    inc    %r15                # i++
    jmp    .Lrow_loop

.Ldone:
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size atax, .-atax
