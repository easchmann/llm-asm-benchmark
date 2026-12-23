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
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp          # align stack to 16 bytes

    # Save arguments in callee-saved registers
    mov    %rsi, %r12        # n
    mov    %rdi, %r13        # m
    mov    %rdx, %r14        # A
    mov    %rcx, %r15        # x
    # r8  = y, r9 = tmp (already in place)

    # Initialize y[j] = 0.0 for j = 0..n-1
    xor    %eax, %eax
    test   %r12, %r12
    jz     .Ly_init_done
.Ly_init_loop:
    movq   $0, (%r8, %rax, 8)
    inc    %rax
    cmp    %r12, %rax
    jl     .Ly_init_loop
.Ly_init_done:

    # Main loop over i = 0..m-1
    xor    %ebx, %ebx        # i = 0
.Li_loop:
    cmp    %r13, %rbx
    jge    .Ldone

    # tmp[i] = 0.0
    movq   $0, (%r9, %rbx, 8)

    # Compute tmp[i] = sum_{j} A[i*n+j] * x[j]
    # Use vectorized loop: process 4 doubles at a time (AVX2)
    xor    %ecx, %ecx        # j = 0
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator (4 doubles)

    # Check if we can do 4 at a time
    mov    %r12, %rax
    and    $3, %rax          # remainder
    mov    %r12, %r11
    sub    %rax, %r11        # r11 = n - remainder  (number of fully vectorizable)
    test   %r11, %r11
    jz     .Lscalar_tmp_only

.Lvector_tmp:
    # For vector: load 4 x[j], 4 A[i*n+j]
    mov    %rbx, %rdx
    imul   %r12, %rdx        # rdx = i*n
    add    %rcx, %rdx        # rdx = i*n + j
    shl    $3, %rdx          # double offset
    lea    (%r14,%rdx), %r10 # A + offset

    vmovupd (%r15,%rcx,8), %ymm1      # x[j..j+3]
    vmovupd (%r10), %ymm2             # A[i*n+j .. +3]
    vfmadd231pd %ymm1, %ymm2, %ymm0   # accumulate

    add    $4, %rcx
    cmp    %r11, %rcx
    jl     .Lvector_tmp

    # Reduce ymm0 to scalar and add to tmp[i]
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovsd  %xmm0, (%r9, %rbx, 8)     # store tmp[i] (first double)

    # Scalar remainder (if any)
    cmp    %r11, %rcx
    jge    .Ltmp_done
.Lscalar_tmp_remainder:
    mov    %rbx, %rdx
    imul   %r12, %rdx
    add    %rcx, %rdx
    movsd  (%r14,%rdx,8), %xmm1
    mulsd  (%r15,%rcx,8), %xmm1
    addsd  (%r9,%rbx,8), %xmm1
    movsd  %xmm1, (%r9,%rbx,8)
    inc    %rcx
    cmp    %r12, %rcx
    jl     .Lscalar_tmp_remainder
    jmp    .Ltmp_done

.Lscalar_tmp_only:
    # Scalar loop for whole n
    vxorpd %xmm0, %xmm0, %xmm0
.Lscalar_tmp_loop:
    cmp    %r12, %rcx
    jge    .Ltmp_done_scalar
    mov    %rbx, %rdx
    imul   %r12, %rdx
    add    %rcx, %rdx
    movsd  (%r14,%rdx,8), %xmm1
    mulsd  (%r15,%rcx,8), %xmm1
    addsd  %xmm1, %xmm0
    inc    %rcx
    jmp    .Lscalar_tmp_loop
.Ltmp_done_scalar:
    movsd  %xmm0, (%r9, %rbx, 8)
    jmp    .Ltmp_done

.Ltmp_done:
    # Now compute y[j] += A[i*n+j] * tmp[i] for j=0..n-1
    # Load tmp[i] once
    movsd  (%r9, %rbx, 8), %xmm7

    # Vectorized update of y for 4 doubles at a time
    xor    %ecx, %ecx        # j = 0
    # Use remainder logic similar to above
    mov    %r12, %rax
    and    $3, %rax
    mov    %r12, %r11
    sub    %rax, %r11
    test   %r11, %r11
    jz     .Lscalar_y_only

.Lvector_y:
    mov    %rbx, %rdx
    imul   %r12, %rdx
    add    %rcx, %rdx
    shl    $3, %rdx
    lea    (%r14,%rdx), %r10

    vbroadcastsd %xmm7, %ymm3           # tmp[i] replicated
    vmovupd (%r10), %ymm4               # A[i*n+j..+3]
    vmulpd  %ymm3, %ymm4, %ymm4         # A * tmp[i]
    vmovupd (%r8,%rcx,8), %ymm5         # y[j..j+3]
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%rcx,8)         # store y

    add    $4, %rcx
    cmp    %r11, %rcx
    jl     .Lvector_y

    # Scalar remainder
    cmp    %r11, %rcx
    jge    .Li_loop_end
.Lscalar_y_remainder:
    mov    %rbx, %rdx
    imul   %r12, %rdx
    add    %rcx, %rdx
    movsd  (%r14,%rdx,8), %xmm1
    mulsd  %xmm7, %xmm1
    addsd  (%r8,%rcx,8), %xmm1
    movsd  %xmm1, (%r8,%rcx,8)
    inc    %rcx
    cmp    %r12, %rcx
    jl     .Lscalar_y_remainder
    jmp    .Li_loop_end

.Lscalar_y_only:
    cmp    %r12, %rcx
    jge    .Li_loop_end
.Lscalar_y_loop:
    mov    %rbx, %rdx
    imul   %r12, %rdx
    add    %rcx, %rdx
    movsd  (%r14,%rdx,8), %xmm1
    mulsd  %xmm7, %xmm1
    addsd  (%r8,%rcx,8), %xmm1
    movsd  %xmm1, (%r8,%rcx,8)
    inc    %rcx
    cmp    %r12, %rcx
    jl     .Lscalar_y_loop

.Li_loop_end:
    inc    %rbx
    jmp    .Li_loop

.Ldone:
    vzeroupper
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.size atax, .-atax
