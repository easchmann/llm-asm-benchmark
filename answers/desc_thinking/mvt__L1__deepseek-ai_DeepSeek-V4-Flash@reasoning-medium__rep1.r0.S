/* mvt: adds matrix-vector products to x1 and x2 */
.section .text
.globl  mvt
.type   mvt, @function

mvt:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers (we may clobber caller-saved)
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # x1
    movq    %rdx, %r14          # x2
    movq    %rcx, %r15          # y1
    movq    %r8,  %rbx          # y2
    movq    %r9,  %rbp          # A

    # Initialize row pointer (rax) and row counter (rcx)
    movq    %rbp, %rax          # rowptr = A
    xorq    %rcx, %rcx          # i = 0

.Lrow_loop:
    # Check if i >= n
    cmpq    %r12, %rcx
    jge     .Ldone

    # --- Initialize dot accumulators for this row ---
    vxorpd  %ymm0, %ymm0, %ymm0   # vector dot accumulator
    vxorpd  %ymm6, %ymm6, %ymm6   # scalar dot accumulator (we'll use ymm6 for scalar part)

    # Broadcast y2[i] to all lanes (ymm4)
    vbroadcastsd (%rbx,%rcx,8), %ymm4

    # --- Inner loop over j (4 elements at a time) ---
    xorq    %r11, %r11          # j = 0
.Linner_loop:
    # If j + 4 > n, go to remainder
    leaq    4(%r11), %rdi
    cmpq    %r12, %rdi
    jg      .Linner_loop_remainder

    # Load A[i*n + j : j+3]
    vmovupd (%rax,%r11,8), %ymm1         # row_j
    vmovupd (%r15,%r11,8), %ymm2         # y1_j

    # Dot product: ymm0 += row_j * y1_j
    vmulpd  %ymm2, %ymm1, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    # Update x2[j : j+3] += row_j * y2[i]
    vmovupd (%r14,%r11,8), %ymm3         # x2_j
    vmulpd  %ymm4, %ymm1, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%r11,8)

    addq    $4, %r11
    jmp     .Linner_loop

.Linner_loop_remainder:
    # Process remaining elements (0..3) scalar
    cmpq    %r12, %r11
    jge     .Linner_done

    # Dot scalar: xmm6[0] += row_j * y1_j
    movsd   (%rax,%r11,8), %xmm1         # row_j
    movsd   (%r15,%r11,8), %xmm2         # y1_j
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm6

    # Update x2[j] scalar
    movsd   (%r14,%r11,8), %xmm3         # x2_j
    movsd   (%rax,%r11,8), %xmm5         # row_j
    mulsd   %xmm4, %xmm5                 # row_j * y2[i]
    addsd   %xmm5, %xmm3
    movsd   %xmm3, (%r14,%r11,8)

    incq    %r11
    jmp     .Linner_loop_remainder

.Linner_done:
    # Reduce ymm0 (4 partial sums) to scalar
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0         # xmm0[0] = low0+high0, xmm0[1] = low1+high1
    vhaddpd %xmm0, %xmm0, %xmm0         # xmm0[0] = sum of all four

    # Add scalar remainder (from xmm6) to dot
    addsd   %xmm6, %xmm0

    # Update x1[i] += dot
    movsd   (%r13,%rcx,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13,%rcx,8)

    # Move row pointer to next row (rowptr += n * 8)
    movq    %r12, %r10
    shlq    $3, %r10                # n * 8
    addq    %r10, %rax              # rowptr = next row

    incq    %rcx                    # i++
    jmp     .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size   mvt, .-mvt
