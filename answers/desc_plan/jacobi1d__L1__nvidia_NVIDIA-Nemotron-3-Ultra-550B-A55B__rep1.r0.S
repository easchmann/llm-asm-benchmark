.section .rodata
    .align 8
LC_1_3:
    .double 0.333333333333333314829616256247390992939472198486328125  # 1.0/3.0 as double

.section .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Prologue: save callee-saved registers and set up frame pointer
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r12        # A base pointer
    movq    %rcx, %r13        # B base pointer

    # Compute limit = (n-2)*8 (byte offset of last element to update, i = n-2)
    movq    %r14, %rbx
    subq    $2, %rbx
    shlq    $3, %rbx          # %rbx = limit

    # Compute vector_limit = limit - 24 (max offset for a full 4-double vector iteration)
    movq    %rbx, %r9
    subq    $24, %r9          # %r9 = vector_limit (may be negative if n-2 < 4)

    # Load constant 1/3 into XMM0 and broadcast to YMM0
    vmovsd  LC_1_3(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Outer loop over tsteps
outer_loop:
    # ---- First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1 .. n-2 ----
    movq    $8, %r8           # offset = 8 (i=1)

vloop_B_from_A:
    cmpq    %r9, %r8          # if offset > vector_limit, exit vector loop
    jg      vloop_B_from_A_end

    # Load three overlapping vectors from A:
    #   V0 = A[i-1] at base_A + offset - 8
    #   V1 = A[i]   at base_A + offset
    #   V2 = A[i+1] at base_A + offset + 8
    vmovupd -8(%r12,%r8), %ymm1   # A[i-1] .. A[i+2]
    vmovupd   (%r12,%r8), %ymm2   # A[i]   .. A[i+3]
    vmovupd  8(%r12,%r8), %ymm3   # A[i+1] .. A[i+4]

    # Sum = V0 + V1 + V2
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4

    # Multiply by 1/3
    vmulpd  %ymm0, %ymm4, %ymm5

    # Store to B[i]
    vmovupd %ymm5, (%r13,%r8)

    addq    $32, %r8          # offset += 4*8 = 32
    jmp     vloop_B_from_A

vloop_B_from_A_end:

# Scalar cleanup for remaining 1-3 elements
scalar_B_from_A:
    cmpq    %rbx, %r8         # if offset > limit, done
    jg      scalar_B_from_A_end

    # Load three scalars from A
    vmovsd  -8(%r12,%r8), %xmm1
    vaddsd    (%r12,%r8), %xmm1, %xmm1
    vaddsd   8(%r12,%r8), %xmm1, %xmm1

    # Multiply by 1/3 (XMM0 holds scalar 1/3)
    vmulsd  %xmm0, %xmm1, %xmm1

    # Store to B[i]
    vmovsd  %xmm1, (%r13,%r8)

    addq    $8, %r8
    jmp     scalar_B_from_A

scalar_B_from_A_end:

    # ---- Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1 .. n-2 ----
    movq    $8, %r8           # offset = 8 (i=1)

vloop_A_from_B:
    cmpq    %r9, %r8          # if offset > vector_limit, exit vector loop
    jg      vloop_A_from_B_end

    # Load three overlapping vectors from B
    vmovupd -8(%r13,%r8), %ymm1   # B[i-1] .. B[i+2]
    vmovupd   (%r13,%r8), %ymm2   # B[i]   .. B[i+3]
    vmovupd  8(%r13,%r8), %ymm3   # B[i+1] .. B[i+4]

    # Sum = V0 + V1 + V2
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4

    # Multiply by 1/3
    vmulpd  %ymm0, %ymm4, %ymm5

    # Store to A[i]
    vmovupd %ymm5, (%r12,%r8)

    addq    $32, %r8
    jmp     vloop_A_from_B

vloop_A_from_B_end:

# Scalar cleanup for remaining 1-3 elements
scalar_A_from_B:
    cmpq    %rbx, %r8         # if offset > limit, done
    jg      scalar_A_from_B_end

    # Load three scalars from B
    vmovsd  -8(%r13,%r8), %xmm1
    vaddsd    (%r13,%r8), %xmm1, %xmm1
    vaddsd   8(%r13,%r8), %xmm1, %xmm1

    # Multiply by 1/3
    vmulsd  %xmm0, %xmm1, %xmm1

    # Store to A[i]
    vmovsd  %xmm1, (%r12,%r8)

    addq    $8, %r8
    jmp     scalar_A_from_B

scalar_A_from_B_end:

    # Decrement outer loop counter and repeat
    decq    %r15
    jnz     outer_loop

    # Epilogue: restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d
