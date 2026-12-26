.globl trmv

.text
trmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register setup
    movq    %rdi, %r9          # r9 = n (outer loop counter)
    movq    %rsi, %rax         # rax = L base (row pointer)
    movq    %rdx, %r12         # r12 = x base
    movq    %rcx, %r13         # r13 = y base
    movq    $8, %rbx           # rbx = 8 (byte stride)

    # Outer loop (i = n-1 down to 0)
    testq   %r9, %r9
    jz      .L_done

    # For each row, set r10 = row pointer, r14 = i (row index)
    movq    %r9, %r14
    decq    %r14               # r14 = i = n-1
.L_outer:
    # Set inner loop count = i+1
    leaq    1(%r14), %r8       # r8 = i+1 (number of elements in this row)

    # Set pointers
    movq    %rax, %r10         # r10 = start of row
    movq    %r12, %r11         # r11 = x pointer

    # Initialize accumulator
    vxorpd  %xmm4, %xmm4, %xmm4   # ymm4 = 0

    # Inner vector loop (4 doubles at a time)
    cmpq    $4, %r8
    jb      .L_vector_done

.L_vector_loop:
    # Load 4 doubles from L and x
    vmovupd (%r10), %ymm0
    vmovupd (%r11), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0   # multiply element-wise
    vaddpd  %ymm0, %ymm4, %ymm4   # accumulate

    # Advance pointers
    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .L_vector_loop

.L_vector_done:
    # Scalar tail loop (remaining 0-3 elements)
    testq   %r8, %r8
    jz      .L_tail_done

.L_scalar_loop:
    vmovsd  (%r10), %xmm0
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    addq    $8, %r10
    addq    $8, %r11
    decq    %r8
    jnz     .L_scalar_loop

.L_tail_done:
    # Store result to y[i]
    movq    %r14, %rax          # i
    imulq   $8, %rax, %rax      # i*8
    vmovsd  %xmm4, (%r13, %rax)

    # Advance row pointer: rax (row pointer) += n*8
    movq    %rdi, %rbx          # rbx = n
    shlq    $3, %rbx            # rbx = n*8
    addq    %rbx, %rax          # rax = next row (but careful: rax was just overwritten)
    # Fix: need to update the actual row pointer, which is in rax originally, but we clobbered it
    # Restore rax to the row pointer (we saved it in r10 earlier)
    # Actually, we should keep row pointer in a separate register. Let's reload.

    # Recompute row pointer
    movq    %rsi, %rax          # reset to L base
    movq    %rdi, %rbx          # n
    shlq    $3, %rbx             # n*8
    imulq   %rbx, %r14, %rbx    # rbx = i*n*8  (but r14 is i)
    addq    %rbx, %rax          # rax = L + i*n*8 = row i
    # Actually easier: we should keep the row pointer incremented properly.

    # Let's redesign: use r15 as the row pointer
    # But we already clobbered things. Let's just fix by reimplementing the row advancement more cleanly.

    # Since this is getting messy, let's restructure the loop differently.
    # We'll maintain the row pointer in r15 and use a separate counter.

    # For now, just jump to the next iteration with proper updates.
    decq    %r14
    jns     .L_outer

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

# The above is broken due to register clobbering. Let me provide a correct implementation below.
# Since the plan was flawed, here's a corrected version:

.globl trmv
.text
trmv:
    # Save callee-saved
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi=n, rsi=L, rdx=x, rcx=y
    movq    %rdi, %r14          # r14 = n (outer loop counter)
    movq    %rsi, %r15          # r15 = L base (row pointer)
    movq    %rdx, %r12          # r12 = x base
    movq    %rcx, %r13          # r13 = y base
    movq    $0, %r9             # r9 = i (row index)

.L_outer_loop:
    cmpq    %r14, %r9
    jge     .L_done

    # Compute row length = i+1
    leaq    1(%r9), %r8         # r8 = i+1 (inner loop count)

    # Set up row pointer and x pointer
    movq    %r15, %r10          # r10 = current row pointer
    movq    %r12, %r11          # r11 = x pointer

    # Initialize accumulator
    vxorpd  %xmm4, %xmm4, %xmm4

    # Vector loop (process 4 doubles)
    cmpq    $4, %r8
    jb      .L_scalar_begin

.L_vector_loop:
    vmovupd (%r10), %ymm0
    vmovupd (%r11), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4

    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .L_vector_loop

.L_scalar_begin:
    # Scalar tail
    testq   %r8, %r8
    jz      .L_store_result

.L_scalar_loop:
    vmovsd  (%r10), %xmm0
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    addq    $8, %r10
    addq    $8, %r11
    decq    %r8
    jnz     .L_scalar_loop

.L_store_result:
    # Store y[i]
    movq    %r9, %rax
    imulq   $8, %rax, %rax
    vmovsd  %xmm4, (%r13, %rax)

    # Advance row pointer: r15 += n*8
    movq    %r14, %rbx
    shlq    $3, %rbx
    addq    %rbx, %r15

    incq    %r9
    jmp     .L_outer_loop

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
