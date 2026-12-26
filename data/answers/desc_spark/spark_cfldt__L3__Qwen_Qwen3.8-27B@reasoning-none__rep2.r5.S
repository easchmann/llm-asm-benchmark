    .text
    .globl spark_cfldt
    .p2align 4
spark_cfldt:
    # Arguments (System V, x86-64):
    # rdi  = n
    # rsi  = q (pointer)
    # xmm0 = dx
    # xmm1 = cfl
    # Return: xmm0

    # Save callee-saved registers
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Allocate stack space for dx and cfl
    sub    $16, %rsp
    movsd  %xmm0, (%rsp)          # [rsp] = dx
    movsd  %xmm1, 8(%rsp)         # [rsp+8] = cfl

    # Initialize max_rate = 0
    xorpd  %xmm0, %xmm0          # xmm0 = max_rate = 0.0

    # r12 = i (cell index, starting at 0)
    xor    %r12, %r12            # r12 = 0

.Lloop:
    cmp    %rdi, %r12
    jge    .Lend_loop

    # Compute byte offset: 7 * i * 8 = 56 * i
    lea    (%rsi,%r12,8), %r13   # r13 = &q[8*i] ... but we need 56*i
    # Actually: 56*i = 8 * 7 * i. Let me compute differently.
    # 56 = 64 - 8, so 56*i = 64*i - 8*i
    mov    %r12, %r14
    shl    $6, %r14              # 64 * i
    mov    %r12, %r15
    shl    $3, %r15              # 8 * i
    sub    %r15, %r14            # 56 * i
    lea    (%rsi,%r14), %r13     # r13 = &q[7*i]

    # Load:
    # density = q[7*i + 0]  at offset 0
    # vx      = q[7*i + 1]  at offset 8
    # pressure= q[7*i + 5]  at offset 40
    # gamma   = q[7*i + 6]  at offset 48

    movsd  (%r13), %xmm2          # xmm2 = density
    movsd  8(%r13), %xmm3         # xmm3 = vx
    movsd  40(%r13), %xmm4        # xmm4 = pressure
    movsd  48(%r13), %xmm5        # xmm5 = gamma

    # Compute c_sound = sqrt(gamma * pressure / density)
    mulsd  %xmm4, %xmm5           # xmm5 = gamma * pressure
    divsd  %xmm2, %xmm5           # xmm5 = gamma * pressure / density
    sqrtsd %xmm5, %xmm5           # xmm5 = c_sound

    # Compute |vx| using sqrt(vx*vx)
    mulsd  %xmm3, %xmm3           # xmm3 = vx * vx
    sqrtsd %xmm3, %xmm3           # xmm3 = |vx|

    # rate = (|vx| + c_sound) / dx
    addsd  %xmm5, %xmm3           # xmm3 = |vx| + c_sound
    divsd  (%rsp), %xmm3          # xmm3 = rate = (|vx| + c_sound) / dx

    # Update max_rate if rate > max_rate
    # ucomisd %xmm3, %xmm0: computes xmm0 - xmm3 in flags
    # If xmm0 < xmm3, CF=1
    ucomisd %xmm3, %xmm0
    jb     .Lupdate_max

.Lnext:
    inc    %r12
    jmp    .Lloop

.Lupdate_max:
    movsd  %xmm3, %xmm0
    inc    %r12
    jmp    .Lloop

.Lend_loop:
    # xmm0 = max_rate
    # Check if max_rate == 0
    # If so, return DBL_MAX
    # Otherwise, return cfl / max_rate

    xorpd  %xmm1, %xmm1           # xmm1 = 0.0
    ucomisd %xmm1, %xmm0          # Compare xmm0 (max_rate) with 0
    jp     .Lreturn_dbl_max       # If unordered (NaN), return DBL_MAX
    je     .Lreturn_dbl_max       # If max_rate == 0, return DBL_MAX

    # Compute cfl / max_rate
    movsd  8(%rsp), %xmm1         # xmm1 = cfl
    divsd  %xmm0, %xmm1           # xmm1 = cfl / max_rate
    movsd  %xmm1, %xmm0           # result in xmm0

.Ldone:
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.Lreturn_dbl_max:
    movsd  .LDBL_MAX(%rip), %xmm0
    jmp    .Ldone

    .section .rodata
    .p2align 3
.LDBL_MAX:
    .double 1.7976931348623157e+308
