    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    movq %rsi, %r12          # r12 = n
    movq %rdx, %r13          # r13 = A base
    movq %rcx, %r14          # r14 = B base

    # Compute n3 = n*n*n
    movq %r12, %rax
    imulq %r12, %rax
    imulq %r12, %rax
    movq %rax, %r15          # r15 = n^3

    # Compute n2 = n*n
    movq %r12, %rax
    imulq %r12, %rax
    movq %rax, %rbp          # rbp = n^2

    # s1 = n*n, s2 = n
    movq %rbp, %r10          # s1 = n^2
    movq %r12, %r11          # s2 = n

    # Main time step loop
    movq %rdi, %rbx          # rbx = tsteps
    
.Ltstep_loop:
    testq %rbx, %rbx
    jz .Ldone

    # --- Step from A to B ---
    # For i from 1 to n-2
    movq $1, %r8             # i
.Li_loop_A_to_B:
    subq $1, %r12            # temporary, better to use separate counter
    addq $1, %r12            # restore

    # Check bounds: i <= n-2
    leaq -2(%r12), %rax
    cmpq %rax, %r8
    jg .Ldone_i_A_B

    # For j from 1 to n-2
    movq $1, %r9             # j
.Lj_loop_A_to_B:
    cmpq %rax, %r9
    jg .Lnext_i_A_B

    # For k from 1 to n-2 (vectorized by 4)
    movq $1, %rcx            # k (use as temp)
.Lk_loop_A_to_B:
    leaq -2(%r12), %rdx
    cmpq %rdx, %rcx
    jg .Lnext_j_A_B

    # Compute base indices
    # idx_center = ((i*n + j)*n + k)
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    shlq $3, %rax            # *8 for doubles
    movq %rax, %rsi

    # Load A values: center, west, east, south, north, bottom, top
    # west = center-1, east=center+1, south=center-n, north=center+n, bottom=center-n2, top=center+n2
    movq %rsi, %rdi
    subq $8, %rdi            # west
    movq %rsi, %rdx
    addq $8, %rdx            # east
    movq %rsi, %rcx
    subq %r11, %rcx          # south ( -n )
    movq %rsi, %r8
    addq %r11, %r8           # north ( +n )
    movq %rsi, %rbp
    subq %r10, %rbp          # bottom ( -n^2 )
    movq %rsi, %r9
    addq %r10, %r9           # top ( +n^2 )

    # Vectorized load 4 doubles (k..k+3)
    vmovupd (%r13,%rsi), %ymm0      # A[center]
    vmovupd (%r13,%rdi), %ymm1      # A[west]
    vmovupd (%r13,%rdx), %ymm2      # A[east]
    vmovupd (%r13,%rcx), %ymm3      # A[south]
    vmovupd (%r13,%r8), %ymm4       # A[north]
    vmovupd (%r13,%rbp), %ymm5      # A[bottom]
    vmovupd (%r13,%r9), %ymm6       # A[top]

    # Compute D_i = (east - 2*center + west) etc.
    vaddpd %ymm2, %ymm1, %ymm7      # east + west
    vmulpd %ymm0, %ymm8, %ymm8      # clear? better to use vfmadd later

    # We'll compute: D_i = (east - 2*center + west), D_j = (north - 2*center + south), D_k = (top - 2*center + bottom)
    vaddpd %ymm1, %ymm2, %ymm7      # east+west
    vsubpd %ymm0, %ymm7, %ymm7      # (east+west) - center
    vsubpd %ymm0, %ymm7, %ymm7      # (east+west) - 2*center   -> D_i

    vaddpd %ymm3, %ymm4, %ymm8      # south+north
    vsubpd %ymm0, %ymm8, %ymm8
    vsubpd %ymm0, %ymm8, %ymm8      # D_j

    vaddpd %ymm5, %ymm6, %ymm9      # bottom+top
    vsubpd %ymm0, %ymm9, %ymm9
    vsubpd %ymm0, %ymm9, %ymm9      # D_k

    # Sum D_i+D_j+D_k
    vaddpd %ymm7, %ymm8, %ymm10
    vaddpd %ymm9, %ymm10, %ymm10

    # Multiply by 0.125
    vmovapd .Lone_eighth(%rip), %ymm11
    vmulpd %ymm11, %ymm10, %ymm10

    # B = A + that
    vaddpd %ymm0, %ymm10, %ymm10
    vmovupd %ymm10, (%r14,%rsi)     # store to B

    # Advance k by 4
    addq $4, %rcx
    jmp .Lk_loop_A_to_B

.Lnext_j_A_B:
    incq %r9
    jmp .Lj_loop_A_to_B

.Lnext_i_A_B:
    incq %r8
    jmp .Li_loop_A_to_B

.Ldone_i_A_B:

    # --- Step from B to A (similar) ---
    movq $1, %r8
.Li_loop_B_to_A:
    leaq -2(%r12), %rax
    cmpq %rax, %r8
    jg .Ldone_step

    movq $1, %r9
.Lj_loop_B_to_A:
    cmpq %rax, %r9
    jg .Lnext_i_B_A

    movq $1, %rcx
.Lk_loop_B_to_A:
    leaq -2(%r12), %rdx
    cmpq %rdx, %rcx
    jg .Lnext_j_B_A

    # Same index computation (now for B)
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movq %rax, %rsi

    movq %rsi, %rdi
    subq $8, %rdi
    movq %rsi, %rdx
    addq $8, %rdx
    movq %rsi, %rcx
    subq %r11, %rcx
    movq %rsi, %r8
    addq %r11, %r8
    movq %rsi, %rbp
    subq %r10, %rbp
    movq %rsi, %r9
    addq %r10, %r9

    vmovupd (%r14,%rsi), %ymm0
    vmovupd (%r14,%rdi), %ymm1
    vmovupd (%r14,%rdx), %ymm2
    vmovupd (%r14,%rcx), %ymm3
    vmovupd (%r14,%r8), %ymm4
    vmovupd (%r14,%rbp), %ymm5
    vmovupd (%r14,%r9), %ymm6

    vaddpd %ymm1, %ymm2, %ymm7
    vsubpd %ymm0, %ymm7, %ymm7
    vsubpd %ymm0, %ymm7, %ymm7

    vaddpd %ymm3, %ymm4, %ymm8
    vsubpd %ymm0, %ymm8, %ymm8
    vsubpd %ymm0, %ymm8, %ymm8

    vaddpd %ymm5, %ymm6, %ymm9
    vsubpd %ymm0, %ymm9, %ymm9
    vsubpd %ymm0, %ymm9, %ymm9

    vaddpd %ymm7, %ymm8, %ymm10
    vaddpd %ymm9, %ymm10, %ymm10
    vmulpd .Lone_eighth(%rip), %ymm10, %ymm10
    vaddpd %ymm0, %ymm10, %ymm10
    vmovupd %ymm10, (%r13,%rsi)

    addq $4, %rcx
    jmp .Lk_loop_B_to_A

.Lnext_j_B_A:
    incq %r9
    jmp .Lj_loop_B_to_A

.Lnext_i_B_A:
    incq %r8
    jmp .Li_loop_B_to_A

.Ldone_step:
    decq %rbx
    jmp .Ltstep_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 32
.Lone_eighth:
    .double 0.125, 0.125, 0.125, 0.125
    .size heat3d, .-heat3d
