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

    # Allocate some stack space for dx and cfl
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
    mov    %r12, %r13
    shl    $6, %r13              # 64 * i
    mov    %r12, %r14
    shl    $3, %r14              # 8 * i
    sub    %r14, %r13            # 56 * i
    add    %rsi, %r13            # r13 = &q[7*i]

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

    # Compute |vx|
    # Use: |vx| = sqrt(vx * vx)
    mulsd  %xmm3, %xmm3           # xmm3 = vx * vx
    sqrtsd %xmm3, %xmm3           # xmm3 = |vx|

    # rate = (|vx| + c_sound) / dx
    addsd  %xmm5, %xmm3           # xmm3 = |vx| + c_sound
    divsd  (%rsp), %xmm3          # xmm3 = rate = (|vx| + c_sound) / dx

    # Update max_rate if rate > max_rate
    # We need to check if xmm0 (max_rate) < xmm3 (rate)
    # ucomisd %xmm3, %xmm0: compares xmm0 (first operand, destination) with xmm3
    # In AT&T syntax: ucomisd src, dst -> compares dst with src
    # Actually, cmpsd/ucomisd in AT&T syntax: ucomisd src, dst
    # This computes dst - src and sets flags based on that.
    # So ucomisd %xmm3, %xmm0 computes xmm0 - xmm3
    # If xmm0 < xmm3, then xmm0 - xmm3 < 0, so CF=1 (for unsigned) or SF=1 (for signed)
    # We want to detect if max_rate < rate, i.e., xmm0 < xmm3
    # Using ucomisd %xmm3, %xmm0: this compares xmm0 with xmm3
    # If xmm0 < xmm3, then CF is set (treat as unsigned) 
    # Actually for floating point, we should use the unordered condition carefully.
    # Let's use a simpler approach: compare and branch based on the result.
    # cmpsd %xmm3, %xmm0 is not valid AT&T syntax for 2-operand with one memory? No, both are XMM.
    # The correct AT&T syntax is: ucomisd %xmm3, %xmm0
    # This instruction: ucomisd xmm1, xmm2/m64 -> compares xmm1 (first source in AT&T is second operand?)
    # Let me recall: In AT&T, the syntax is: instr src, dst
    # For ucomisd: ucomisd src, dst -> dst - src
    # So ucomisd %xmm3, %xmm0 -> xmm0 - xmm3
    # We want to know if xmm0 < xmm3, which means xmm0 - xmm3 < 0
    # For signed float comparison, if the result is negative, SF=1, and if zero, ZF=1
    # We can use jl (jump if less) for signed comparison, but that's for integers.
    # For floating point, after ucomisd:
    # If dst < src (i.e., xmm0 < xmm3), then CF=1 (carry flag set, meaning "borrow")
    # So we can use jb (jump if below) to detect xmm0 < xmm3
    ucomisd %xmm3, %xmm0           # Compare xmm0 (max_rate) with xmm3 (rate): computes xmm0 - xmm3
    jb     .Lupdate_max            # If xmm0 < xmm3 (CF=1), update max_rate

    # No update, next cell
    inc    %r12
    jmp    .Lloop

.Lupdate_max:
    movsd  %xmm3, %xmm0           # max_rate = rate
    inc    %r12
    jmp    .Lloop

.Lend_loop:
    # xmm0 = max_rate
    # Check if max_rate == 0
    # If so, return DBL_MAX
    # Otherwise, return cfl / max_rate

    # Check for zero
    xorpd  %xmm1, %xmm1           # xmm1 = 0.0
    ucomisd %xmm1, %xmm0          # Compare xmm0 (max_rate) with 0 (xmm1): computes xmm0 - 0
    jp     .Lreturn_dbl_max       # If unordered (NaN), handle as DBL_MAX (shouldn't happen)
    je     .Lreturn_dbl_max       # If max_rate == 0, return DBL_MAX

    # Compute cfl / max_rate
    movsd  8(%rsp), %xmm1         # xmm1 = cfl
    divsd  %xmm0, %xmm1           # xmm1 = cfl / max_rate
    movsd  %xmm1, %xmm0           # result in xmm0

    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.Lreturn_dbl_max:
    # Return DBL_MAX
    movsd  .LDBL_MAX(%rip), %xmm0
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .section .rodata
    .p2align 3
.LDBL_MAX:
    .double 1.7976931348623157e+308
