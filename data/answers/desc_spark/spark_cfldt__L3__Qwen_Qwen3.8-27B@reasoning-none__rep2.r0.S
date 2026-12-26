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

    # Load dx and cfl into callee-saved xmm registers
    # We'll use xmm6 for dx, xmm7 for cfl
    # But we need to make sure they're saved. Let's just use the stack or other registers.
    # Actually, xmm6-xmm15 are callee-saved in the sense that the caller expects them preserved,
    # but we can use them freely as long as we restore. Let's just use them without saving
    # since we don't need to preserve them for the caller (they're callee-saved, meaning WE must
    # preserve them if we use them). So let's save them.
    # Actually, for simplicity, let me just use the stack or reload as needed.
    # Let me use: store dx and cfl on the stack.

    mov    $-8, %rsp              # Align stack to 16 bytes (optional, but good practice)
    # Actually, let me not worry about alignment for now and just use registers.

    # Let me use xmm5 for dx, xmm6 for cfl. These are callee-saved, so I need to save/restore.
    # Simpler: just reload from the original xmm0/xmm1 at each iteration? No, that's wasteful.
    # Let me just save them to memory on the stack.

    # Allocate some stack space
    sub    $32, %rsp
    movsd  %xmm0, (%rsp)          # [rsp] = dx
    movsd  %xmm1, 8(%rsp)         # [rsp+8] = cfl

    # Initialize max_rate = 0
    xorpd  %xmm0, %xmm0          # xmm0 = max_rate = 0.0

    # r12 = i (cell index, starting at 0)
    # We'll iterate i from 0 to n-1
    xor    %r12, %r12            # r12 = 0

.Lloop:
    cmp    %rdi, %r12
    jge    .Lend_loop

    # Compute byte offset: 7 * i * 8 = 56 * i
    # Use: offset = i * 56
    lea    (%rsi, %r12, 56), %r13   # r13 = &q[7*i]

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
    # Load dx from stack
    divsd  (%rsp), %xmm3          # xmm3 = rate = (|vx| + c_sound) / dx

    # Update max_rate if rate > max_rate
    # Compare: if max_rate < rate, then max_rate = rate
    # cmpsd xmm3, xmm0: compares xmm0 with xmm3
    # If xmm0 < xmm3 (i.e., max_rate < rate), CF is set
    cmpsd  %xmm3, %xmm0           # Compare max_rate (xmm0) with rate (xmm3)
    jb     .Lupdate_max           # If max_rate < rate, update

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
    # Use: if max_rate is exactly 0.0
    # We can use: cmpsd with 0, or use the fact that we initialized to 0
    # Let's compare with 0
    xorpd  %xmm1, %xmm1           # xmm1 = 0.0
    cmpsd  %xmm1, %xmm0           # Compare max_rate with 0
    je     .Lreturn_dbl_max       # If max_rate == 0, return DBL_MAX

    # Compute cfl / max_rate
    # cfl is at [rsp+8]
    movsd  8(%rsp), %xmm1         # xmm1 = cfl
    divsd  %xmm0, %xmm1           # xmm1 = cfl / max_rate
    movsd  %xmm1, %xmm0           # result in xmm0

    add    $32, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.Lreturn_dbl_max:
    # Return DBL_MAX
    # DBL_MAX = 1.7976931348623157e+308 = 0x7FEFFFFFFFFFFFFF
    movsd  .LDBL_MAX(%rip), %xmm0
    add    $32, %rsp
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
