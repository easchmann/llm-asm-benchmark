.globl heat3d
.text

heat3d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    
    movq %rdi, %rbx          # tsteps
    movq %rsi, %r12          # n
    movq %rdx, %r13          # A
    movq %rcx, %r14          # B
    
    # constants
    movsd .Lc_0125(%rip), %xmm8
    movsd .Lc_2(%rip), %xmm9
    vbroadcastsd %xmm8, %ymm8
    vbroadcastsd %xmm9, %ymm9

.Ltime_loop:
    testq %rbx, %rbx
    jz .Ldone
    
    # === A -> B ===
    movq $1, %rbp             # i
    
.Li_loop_AB:
    # compute &A[i][0][0] and &B[i][0][0]
    movq %r12, %rax
    imulq %r12, %rax
    shlq $3, %rax             # plane_stride = n*n*8
    imulq %rbp, %rax
    leaq (%r13,%rax), %r8     # &A[i][0][0]
    leaq (%r14,%rax), %r9     # &B[i][0][0]
    
    movq $1, %r10             # j
    
.Lj_loop_AB:
    # compute &A[i][j][0] and &B[i][j][0]
    movq %r12, %rax
    shlq $3, %rax             # row_stride = n*8
    imulq %r10, %rax
    leaq (%r8,%rax), %rsi     # ptr_center_A
    leaq (%r9,%rax), %rdi     # ptr_center_B
    
    # Save i, j on stack
    pushq %rbp
    pushq %r10
    
    # Compute stencil pointers
    leaq -8(%rsi), %rcx       # prev_k
    leaq 8(%rsi), %rdx        # next_k
    movq %r12, %rax
    imulq %r12, %rax
    shlq $3, %rax             # plane_stride
    movq %rsi, %r8
    subq %rax, %r8            # prev_i
    movq %rsi, %r9
    addq %rax, %r9            # next_i
    movq %r12, %rax
    shlq $3, %rax             # row_stride
    movq %rsi, %r10
    subq %rax, %r10           # prev_j
    movq %rsi, %r11
    addq %rax, %r11           # next_j
    
    # Vector count = (n-2)/4
    movq %r12, %rax
    subq $2, %rax
    movq %rax, %r15           # L = n-2
    shrq $2, %r15             # vcnt = L/4
    
    testq %r15, %r15
    jz .Lscalar_rem_AB
    
.Lvector_loop_AB:
    vmovupd (%rcx), %ymm0
    vmovupd (%rdx), %ymm1
    vmovupd (%r8), %ymm2
    vmovupd (%r9), %ymm3
    vmovupd (%r10), %ymm4
    vmovupd (%r11), %ymm5
    vmovupd (%rsi), %ymm6
    
    # D_i = next_i + prev_i - 2*center
    vaddpd %ymm2, %ymm3, %ymm7
    vsubpd %ymm6, %ymm7, %ymm7
    vsubpd %ymm6, %ymm7, %ymm7
    
    # D_j = next_j + prev_j - 2*center
    vaddpd %ymm4, %ymm5, %ymm2
    vsubpd %ymm6, %ymm2, %ymm2
    vsubpd %ymm6, %ymm2, %ymm2
    
    # D_k = next_k + prev_k - 2*center
    vaddpd %ymm0, %ymm1, %ymm3
    vsubpd %ymm6, %ymm3, %ymm3
    vsubpd %ymm6, %ymm3, %ymm3
    
    # sum = D_i + D_j + D_k
    vaddpd %ymm2, %ymm7, %ymm7
    vaddpd %ymm3, %ymm7, %ymm7
    
    # scale by 0.125
    vmulpd %ymm8, %ymm7, %ymm7
    
    # B = A + scaled
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rdi)
    
    addq $32, %rsi
    addq $32, %rdi
    addq $32, %rcx
    addq $32, %rdx
    addq $32, %r8
    addq $32, %r9
    addq $32, %r10
    addq $32, %r11
    
    decq %r15
    jnz .Lvector_loop_AB
    
.Lscalar_rem_AB:
    # rem = (n-2) % 4
    movq %r12, %rax
    subq $2, %rax
    andq $3, %rax
    movq %rax, %r15
    
    testq %r15, %r15
    jz .Lnext_j_AB
    
.Lscalar_loop_AB:
    movsd (%rsi), %xmm0
    movsd -8(%rsi), %xmm1
    movsd 8(%rsi), %xmm2
    movsd (%r8), %xmm3
    movsd (%r9), %xmm4
    movsd (%r10), %xmm5
    movsd (%r11), %xmm6
    
    addsd %xmm3, %xmm4
    subsd %xmm0, %xmm4
    subsd %xmm0, %xmm4
    addsd %xmm5, %xmm6
    subsd %xmm0, %xmm6
    subsd %xmm0, %xmm6
    addsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm2
    
    addsd %xmm4, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm8, %xmm6
    addsd %xmm0, %xmm6
    movsd %xmm6, (%rdi)
    
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rcx
    addq $8, %rdx
    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11
    decq %r15
    jnz .Lscalar_loop_AB
    
.Lnext_j_AB:
    # restore j, i
    popq %r10
    popq %rbp
    
    incq %r10
    cmpq %r12, %r10
    jl .Lj_loop_AB
    
    incq %rbp
    cmpq %r12, %rbp
    jl .Li_loop_AB
    
    # === B -> A ===
    movq $1, %rbp
.Li_loop_BA:
    movq %r12, %rax
    imulq %r12, %rax
    shlq $3, %rax
    imulq %rbp, %rax
    leaq (%r14,%rax), %r8     # &B[i][0][0]
    leaq (%r13,%rax), %r9     # &A[i][0][0]
    
    movq $1, %r10
.Lj_loop_BA:
    movq %r12, %rax
    shlq $3, %rax
    imulq %r10, %rax
    leaq (%r8,%rax), %rsi     # ptr_center_B
    leaq (%r9,%rax), %rdi     # ptr_center_A
    
    pushq %rbp
    pushq %r10
    
    leaq -8(%rsi), %rcx
    leaq 8(%rsi), %rdx
    movq %r12, %rax
    imulq %r12, %rax
    shlq $3, %rax
    movq %rsi, %r8
    subq %rax, %r8
    movq %rsi, %r9
    addq %rax, %r9
    movq %r12, %rax
    shlq $3, %rax
    movq %rsi, %r10
    subq %rax, %r10
    movq %rsi, %r11
    addq %rax, %r11
    
    movq %r12, %rax
    subq $2, %rax
    shrq $2, %rax
    movq %rax, %r15
    
    testq %r15, %r15
    jz .Lscalar_rem_BA
    
.Lvector_loop_BA:
    vmovupd (%rcx), %ymm0
    vmovupd (%rdx), %ymm1
    vmovupd (%r8), %ymm2
    vmovupd (%r9), %ymm3
    vmovupd (%r10), %ymm4
    vmovupd (%r11), %ymm5
    vmovupd (%rsi), %ymm6
    
    vaddpd %ymm2, %ymm3, %ymm7
    vsubpd %ymm6, %ymm7, %ymm7
    vsubpd %ymm6, %ymm7, %ymm7
    
    vaddpd %ymm4, %ymm5, %ymm2
    vsubpd %ymm6, %ymm2, %ymm2
    vsubpd %ymm6, %ymm2, %ymm2
    
    vaddpd %ymm0, %ymm1, %ymm3
    vsubpd %ymm6, %ymm3, %ymm3
    vsubpd %ymm6, %ymm3, %ymm3
    
    vaddpd %ymm2, %ymm7, %ymm7
    vaddpd %ymm3, %ymm7, %ymm7
    vmulpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rdi)
    
    addq $32, %rsi
    addq $32, %rdi
    addq $32, %rcx
    addq $32, %rdx
    addq $32, %r8
    addq $32, %r9
    addq $32, %r10
    addq $32, %r11
    
    decq %r15
    jnz .Lvector_loop_BA
    
.Lscalar_rem_BA:
    movq %r12, %rax
    subq $2, %rax
    andq $3, %rax
    movq %rax, %r15
    
    testq %r15, %r15
    jz .Lnext_j_BA
    
.Lscalar_loop_BA:
    movsd (%rsi), %xmm0
    movsd -8(%rsi), %xmm1
    movsd 8(%rsi), %xmm2
    movsd (%r8), %xmm3
    movsd (%r9), %xmm4
    movsd (%r10), %xmm5
    movsd (%r11), %xmm6
    
    addsd %xmm3, %xmm4
    subsd %xmm0, %xmm4
    subsd %xmm0, %xmm4
    addsd %xmm5, %xmm6
    subsd %xmm0, %xmm6
    subsd %xmm0, %xmm6
    addsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm2
    
    addsd %xmm4, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm8, %xmm6
    addsd %xmm0, %xmm6
    movsd %xmm6, (%rdi)
    
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rcx
    addq $8, %rdx
    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11
    decq %r15
    jnz .Lscalar_loop_BA
    
.Lnext_j_BA:
    popq %r10
    popq %rbp
    
    incq %r10
    cmpq %r12, %r10
    jl .Lj_loop_BA
    
    incq %rbp
    cmpq %r12, %rbp
    jl .Li_loop_BA
    
    decq %rbx
    jmp .Ltime_loop

.Ldone:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.Lc_0125: .double 0.125
.Lc_2: .double 2.0
