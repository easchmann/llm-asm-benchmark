    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .text

jacobi2d:
    # Callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %rbx          # tsteps
    movq    %rsi, %r12          # n
    movq    %rdx, %r13          # A
    movq    %rcx, %r14          # B

    # r15 = n * 8 (byte stride between rows)
    movq    %r12, %r15
    shlq    $3, %r15

    # Broadcast 0.2 into ymm0 for vector multiplication
    vbroadcastsd .LC0(%rip), %ymm0

    # Outer loop over tsteps
.Lstep_loop:

    # -------- Update B from A --------
    # Pointers for the three source rows (A) and destination row (B)
    movq    %r13, %r8           # up   = A + 0
    movq    %r13, %r9
    addq    %r15, %r9           # mid  = A + n
    movq    %r9, %r10
    addq    %r15, %r10          # down = A + 2*n
    movq    %r14, %r11
    addq    %r15, %r11          # dest = B + n

    # row_count = n - 2
    movq    %r12, %rcx
    subq    $2, %rcx
    jle     .Lrow_done_B        # if n <= 2, skip (but n >= 3)

.Lrow_loop_B:
    # Inner loop over columns (j = 1 .. n-2)
    movq    $1, %rdi            # j = 1
    movq    %r12, %rax
    subq    $2, %rax            # limit = n - 2

.Lcol_loop_B:
    cmpq    %rax, %rdi
    jg      .Lcol_done_B        # if j > limit, done

    # Check if we can process 4 elements (j+3 <= limit)
    leaq    3(%rdi), %rsi
    cmpq    %rax, %rsi
    jle     .Lvector_B

    # ----- Scalar processing -----
    movsd   (%r8,%rdi,8), %xmm1    # up[j]
    addsd   (%r9,%rdi,8), %xmm1    # + mid[j]
    addsd   (%r10,%rdi,8), %xmm1   # + down[j]
    addsd   -8(%r9,%rdi,8), %xmm1  # + mid[j-1]
    addsd   8(%r9,%rdi,8), %xmm1   # + mid[j+1]
    mulsd   .LC0(%rip), %xmm1      # * 0.2
    movsd   %xmm1, (%r11,%rdi,8)   # dest[j] = result
    incq    %rdi
    jmp     .Lcol_loop_B

.Lvector_B:
    # ----- Vector processing (4 doubles) -----
    vmovupd (%r8,%rdi,8), %ymm1    # up[j..j+3]
    vmovupd (%r9,%rdi,8), %ymm2    # mid[j..j+3]
    vmovupd (%r10,%rdi,8), %ymm3   # down[j..j+3]
    vmovupd -8(%r9,%rdi,8), %ymm4  # mid[j-1..j+2]
    vmovupd 8(%r9,%rdi,8), %ymm5   # mid[j+1..j+4]

    vaddpd  %ymm2, %ymm1, %ymm1    # up + mid
    vaddpd  %ymm3, %ymm1, %ymm1    # + down
    vaddpd  %ymm4, %ymm1, %ymm1    # + left
    vaddpd  %ymm5, %ymm1, %ymm1    # + right
    vmulpd  %ymm0, %ymm1, %ymm1    # * 0.2
    vmovupd %ymm1, (%r11,%rdi,8)   # dest[j..j+3] = result

    addq    $4, %rdi
    jmp     .Lcol_loop_B

.Lcol_done_B:
    # Move to next row
    addq    %r15, %r8
    addq    %r15, %r9
    addq    %r15, %r10
    addq    %r15, %r11
    decq    %rcx
    jnz     .Lrow_loop_B
.Lrow_done_B:

    # -------- Update A from B --------
    # Pointers for source rows (B) and destination row (A)
    movq    %r14, %r8           # up   = B + 0
    movq    %r14, %r9
    addq    %r15, %r9           # mid  = B + n
    movq    %r9, %r10
    addq    %r15, %r10          # down = B + 2*n
    movq    %r13, %r11
    addq    %r15, %r11          # dest = A + n

    # row_count = n - 2
    movq    %r12, %rcx
    subq    $2, %rcx
    jle     .Lrow_done_A

.Lrow_loop_A:
    # Inner loop over columns (j = 1 .. n-2)
    movq    $1, %rdi            # j = 1
    movq    %r12, %rax
    subq    $2, %rax            # limit = n - 2

.Lcol_loop_A:
    cmpq    %rax, %rdi
    jg      .Lcol_done_A

    # Check if we can process 4 elements
    leaq    3(%rdi), %rsi
    cmpq    %rax, %rsi
    jle     .Lvector_A

    # ----- Scalar processing -----
    movsd   (%r8,%rdi,8), %xmm1    # up[j]
    addsd   (%r9,%rdi,8), %xmm1    # + mid[j]
    addsd   (%r10,%rdi,8), %xmm1   # + down[j]
    addsd   -8(%r9,%rdi,8), %xmm1  # + mid[j-1]
    addsd   8(%r9,%rdi,8), %xmm1   # + mid[j+1]
    mulsd   .LC0(%rip), %xmm1      # * 0.2
    movsd   %xmm1, (%r11,%rdi,8)   # dest[j] = result
    incq    %rdi
    jmp     .Lcol_loop_A

.Lvector_A:
    # ----- Vector processing (4 doubles) -----
    vmovupd (%r8,%rdi,8), %ymm1    # up[j..j+3]
    vmovupd (%r9,%rdi,8), %ymm2    # mid[j..j+3]
    vmovupd (%r10,%rdi,8), %ymm3   # down[j..j+3]
    vmovupd -8(%r9,%rdi,8), %ymm4  # mid[j-1..j+2]
    vmovupd 8(%r9,%rdi,8), %ymm5   # mid[j+1..j+4]

    vaddpd  %ymm2, %ymm1, %ymm1    # up + mid
    vaddpd  %ymm3, %ymm1, %ymm1    # + down
    vaddpd  %ymm4, %ymm1, %ymm1    # + left
    vaddpd  %ymm5, %ymm1, %ymm1    # + right
    vmulpd  %ymm0, %ymm1, %ymm1    # * 0.2
    vmovupd %ymm1, (%r11,%rdi,8)   # dest[j..j+3] = result

    addq    $4, %rdi
    jmp     .Lcol_loop_A

.Lcol_done_A:
    # Move to next row
    addq    %r15, %r8
    addq    %r15, %r9
    addq    %r15, %r10
    addq    %r15, %r11
    decq    %rcx
    jnz     .Lrow_loop_A
.Lrow_done_A:

    # Decrement tsteps, loop if not finished
    decq    %rbx
    jnz     .Lstep_loop

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
