.section .text
.global jacobi1d
.type jacobi1d, @function

jacobi1d:
    # Prologue: save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Arguments: tsteps (RDI), n (RSI), A (RDX), B (RCX)
    mov     %rdi, %rbx        # tsteps
    mov     %rsi, %rbp        # n
    mov     %rdx, %r12        # A
    mov     %rcx, %r13        # B

    # Load constant 1/3 into YMM0 (four copies)
    vmovapd one_third_vec(%rip), %ymm0

    # Outer loop over time steps
outer_loop:
    # ---------- Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i=1..n-2 ----------
    mov     %rbp, %rax
    sub     $2, %rax              # n-2 (number of interior points)
    mov     %rax, %r14
    shr     $2, %r14              # vector iterations (each processes 4 doubles)
    and     $3, %rax              # remainder (0..3)

    mov     %r12, %rsi            # src = A
    mov     %r13, %rdi            # dst = B
    xor     %r15, %r15            # byte offset for vector loads (multiple of 32)

    test    %r14, %r14
    jz      1f                    # skip vector loop if none

vector_B_loop:
    vmovupd (%rsi,%r15), %ymm1            # A[i-1] .. A[i+2]
    vmovupd 8(%rsi,%r15), %ymm2           # A[i]   .. A[i+3]
    vmovupd 16(%rsi,%r15), %ymm3          # A[i+1] .. A[i+4]
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4           # multiply by 1/3
    vmovupd %ymm4, 8(%rdi,%r15)           # store to B[i] .. B[i+3]
    add     $32, %r15
    dec     %r14
    jnz     vector_B_loop

1:  # scalar remainder loop for B
    mov     %rax, %rcx
    test    %rcx, %rcx
    jz      step1_done

scalar_B_loop:
    movsd   (%rsi,%r15), %xmm1            # A[i-1]
    addsd   8(%rsi,%r15), %xmm1           # A[i]
    addsd   16(%rsi,%r15), %xmm1          # A[i+1]
    vmulsd  %xmm0, %xmm1, %xmm1           # multiply by 1/3 (low lane of %xmm0)
    movsd   %xmm1, 8(%rdi,%r15)           # B[i]
    add     $8, %r15
    dec     %rcx
    jnz     scalar_B_loop

step1_done:
    # ---------- Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i=1..n-2 ----------
    mov     %rbp, %rax
    sub     $2, %rax
    mov     %rax, %r14
    shr     $2, %r14
    and     $3, %rax

    mov     %r13, %rsi            # src = B
    mov     %r12, %rdi            # dst = A
    xor     %r15, %r15

    test    %r14, %r14
    jz      2f

vector_A_loop:
    vmovupd (%rsi,%r15), %ymm1
    vmovupd 8(%rsi,%r15), %ymm2
    vmovupd 16(%rsi,%r15), %ymm3
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, 8(%rdi,%r15)
    add     $32, %r15
    dec     %r14
    jnz     vector_A_loop

2:  # scalar remainder loop for A
    mov     %rax, %rcx
    test    %rcx, %rcx
    jz      step2_done

scalar_A_loop:
    movsd   (%rsi,%r15), %xmm1
    addsd   8(%rsi,%r15), %xmm1
    addsd   16(%rsi,%r15), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, 8(%rdi,%r15)
    add     $8, %r15
    dec     %rcx
    jnz     scalar_A_loop

step2_done:
    # Next time step
    dec     %rbx
    jnz     outer_loop

    # Epilogue: restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.section .rodata
.align 32
one_third_vec:
    .double 0.333333333333333333333333333333333333
    .double 0.333333333333333333333333333333333333
    .double 0.333333333333333333333333333333333333
    .double 0.333333333333333333333333333333333333
