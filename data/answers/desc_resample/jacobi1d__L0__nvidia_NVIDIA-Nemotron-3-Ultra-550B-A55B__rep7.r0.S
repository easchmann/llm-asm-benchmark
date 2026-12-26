.section .rodata
.align 32
one_third:
    .quad 0x3fd5555555555555   # 1.0/3.0 as double

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13

    # Argument registers: rdi=tsteps, rsi=n, rdx=A, rcx=B
    mov     %rdi, %rbx          # tsteps counter
    mov     %rdx, %r12          # A
    mov     %rcx, %r13          # B
    mov     %rsi, %rsi          # n (already in rsi)
    sub     $2, %rsi            # n_interior = n-2
    mov     %rsi, %r10
    shr     $2, %r10            # vector_count = n_interior / 4
    mov     %rsi, %r11
    and     $3, %r11            # remainder = n_interior % 4

    # Broadcast 1/3.0 to ymm3 (and xmm3 for scalar)
    vbroadcastsd one_third(%rip), %ymm3

.timestep_loop:
    # ---------- First loop: B[i] = (A[i-1]+A[i]+A[i+1])/3 ----------
    mov     $1, %rdi            # i = 1
    mov     %r10, %rcx          # vector_count
    test    %rcx, %rcx
    jz      .scalar_B_start

.vector_B_loop:
    vmovupd (%r12,%rdi,8), %ymm1        # A[i]   (base index i, but we need i-1, i, i+1)
    vmovupd -8(%r12,%rdi,8), %ymm0      # A[i-1]
    vmovupd 8(%r12,%rdi,8), %ymm2       # A[i+1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rdi,8)        # B[i]
    add     $4, %rdi
    dec     %rcx
    jnz     .vector_B_loop

.scalar_B_start:
    mov     %r11, %rcx          # remainder
    test    %rcx, %rcx
    jz      .loop_B_done

.scalar_B_loop:
    vmovsd  -8(%r12,%rdi,8), %xmm0      # A[i-1]
    vaddsd  (%r12,%rdi,8), %xmm0, %xmm0 # + A[i]
    vaddsd  8(%r12,%rdi,8), %xmm0, %xmm0# + A[i+1]
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rdi,8)        # B[i]
    inc     %rdi
    dec     %rcx
    jnz     .scalar_B_loop

.loop_B_done:

    # ---------- Second loop: A[i] = (B[i-1]+B[i]+B[i+1])/3 ----------
    mov     $1, %rdi            # i = 1
    mov     %r10, %rcx          # vector_count
    test    %rcx, %rcx
    jz      .scalar_A_start

.vector_A_loop:
    vmovupd (%r13,%rdi,8), %ymm1        # B[i]
    vmovupd -8(%r13,%rdi,8), %ymm0      # B[i-1]
    vmovupd 8(%r13,%rdi,8), %ymm2       # B[i+1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rdi,8)        # A[i]
    add     $4, %rdi
    dec     %rcx
    jnz     .vector_A_loop

.scalar_A_start:
    mov     %r11, %rcx          # remainder
    test    %rcx, %rcx
    jz      .loop_A_done

.scalar_A_loop:
    vmovsd  -8(%r13,%rdi,8), %xmm0      # B[i-1]
    vaddsd  (%r13,%rdi,8), %xmm0, %xmm0 # + B[i]
    vaddsd  8(%r13,%rdi,8), %xmm0, %xmm0# + B[i+1]
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rdi,8)        # A[i]
    inc     %rdi
    dec     %rcx
    jnz     .scalar_A_loop

.loop_A_done:

    dec     %rbx
    jnz     .timestep_loop

    # Epilogue: restore callee-saved registers
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size jacobi1d, .-jacobi1d
