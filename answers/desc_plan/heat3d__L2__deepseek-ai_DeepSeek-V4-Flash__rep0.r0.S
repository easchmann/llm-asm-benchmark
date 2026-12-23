    .text
    .globl heat3d

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    # Check if n < 3 (no interior points)
    cmp $3, %rsi
    jl .Lreturn

    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Move arguments to callee-saved registers
    mov %rsi, %rbx          # rbx = n
    mov %rdi, %r15          # r15 = tsteps

    # Precompute strides
    lea (%rbx,%rbx,8), %rax    # rax = n * 8 (row stride in bytes)
    imul %rbx, %rbx            # rbx = n * n (now n*n for plane stride)
    lea (%rbx,%rbx,8), %r12    # r12 = n*n * 8 (plane stride in bytes)

    # Compute interior start offset
    lea 1(%rbx,%rbx), %r13     # r13 = n*n + n + 1 (element offset for (1,1,1))
    imul $8, %r13              # byte offset

    # Loop over tsteps
.Ltstep_loop:
    test %r15, %r15
    jz .Ldone
    dec %r15

    # Phase 1: B = stencil(A)
    mov %rdx, %r14          # r14 = current pointer in source
    add %r13, %r14          # r14 = A + offset(1,1,1)

    # Setup inner loop bounds
    lea -2(%rbx), %rax      # n-2
    mov %rax, %r10          # r10 = i_count = n-2

    # i loop
.Li_loop_1:
    mov %r10, %r9           # r9 = j_count = n-2

    # j loop
.Lj_loop_1:
    # Inner k vector loop: process 4 doubles
    mov %r9, %r11           # r11 = k_count = n-2
    mov %r11, %r8
    shr $2, %r8             # r8 = k_count / 4 (vector iterations)
    test %r8, %r8
    jz .Ltail_1

.Lvec_loop_1:
    # Load center and neighbors
    vmovupd (%r14), %ymm0        # center A[i,j,k..k+3]
    vmovupd -8(%r14), %ymm1      # A[i,j,k-1..]
    vmovupd 8(%r14), %ymm2       # A[i,j,k+1..]
    vmovupd (%r14,%r12), %ymm3   # A[i+1,j,k..]
    vsubpd %r12, %r14, %rax
    vmovupd (%rax), %ymm4        # A[i-1,j,k..]

    # Compute row strides: need n in bytes
    mov %rbx, %rax
    imul $8, %rax                # rax = n*8 (row stride)
    vmovupd (%r14,%rax), %ymm5   # A[i,j+1,k..]
    vsubpd %rax, %r14, %rdx
    vmovupd (%rdx), %ymm6        # A[i,j-1,k..]

    # Sum neighbors
    vaddpd %ymm1, %ymm2, %ymm7   # k neighbors
    vaddpd %ymm3, %ymm4, %ymm8   # i neighbors
    vaddpd %ymm7, %ymm8, %ymm7   # k+i
    vaddpd %ymm5, %ymm6, %ymm8   # j neighbors
    vaddpd %ymm7, %ymm8, %ymm7   # total sum

    # Compute 6*center
    vmovapd .Lconst6(%rip), %ymm8
    vmulpd %ymm0, %ymm8, %ymm8   # 6*center

    # result = center + 0.125*(sum - 6*center)
    vsubpd %ymm8, %ymm7, %ymm7   # sum - 6*center
    vmovapd .Lconst0125(%rip), %ymm8
    vmulpd %ymm8, %ymm7, %ymm7   # 0.125 * (sum - 6*center)
    vaddpd %ymm0, %ymm7, %ymm7   # center + ...

    # Store to destination (B)
    mov %rcx, %rax
    lea (%rax,%r13), %rax        # B + offset(1,1,1)
    mov %r14, %rdx
    sub %rdx, %rax               # offset from A start to B start
    vmovupd %ymm7, (%rax,%r14)   # B[i,j,k..] = result

    # Advance pointers
    add $32, %r14                # +4 doubles
    dec %r8
    jnz .Lvec_loop_1

.Ltail_1:
    # Scalar tail handling (remaining k = 0..3)
    mov %r9, %r8
    and $3, %r8                  # remainder
    test %r8, %r8
    jz .Lnext_j_1

.Lscalar_loop_1:
    # Scalar stencil
    movsd (%r14), %xmm0          # center
    movsd -8(%r14), %xmm1
    movsd 8(%r14), %xmm2
    movsd (%r14,%r12), %xmm3     # i+1
    subq %r12, %rax
    movsd (%r14,%rax), %xmm4     # i-1 (rax holds negative plane stride)
    # row stride
    mov %rbx, %rax
    imul $8, %rax
    movsd (%r14,%rax), %xmm5     # j+1
    subq %rax, %r14
    movsd (%r14), %xmm6          # j-1

    # Compute sum
    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm2, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm4, %xmm6           # total

    # result = center + 0.125*(sum - 6*center)
    movsd .Lconst6s(%rip), %xmm7
    mulsd %xmm0, %xmm7
    subsd %xmm7, %xmm6
    movsd .Lconst0125s(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm0, %xmm6

    # Store
    mov %rcx, %rax
    lea (%rax,%r13), %rax
    subq %r14, %rax              # need original r14
    addq %r14, %rax
    movsd %xmm6, (%rax)

    addq $8, %r14
    dec %r8
    jnz .Lscalar_loop_1

.Lnext_j_1:
    # Move to next j: add (n-2)*8 to skip interior row, but we need to handle boundaries
    # Actually we process one row at a time. After finishing interior k, move to next j
    mov %rbx, %rax
    imul $8, %rax                # row_stride
    add %rax, %r14               # skip to next j
    dec %r9
    jnz .Lj_loop_1

    # Move to next i: add plane_stride - (n-2)*row_stride?  
    # Simpler: skip to next plane
    add %r12, %r14               # skip to next i
    dec %r10
    jnz .Li_loop_1

    # Phase 2: A = stencil(B)   (swap source/dest)
    mov %rcx, %r14          # r14 = B
    add %r13, %r14
    mov %rdx, %rcx          # swap    (now rcx = A for dest)

    # Same loops but with rdx as source (now r14) and rcx as dest
    lea -2(%rbx), %rax
    mov %rax, %r10

.Li_loop_2:
    mov %r10, %r9

.Lj_loop_2:
    mov %r9, %r11
    mov %r11, %r8
    shr $2, %r8
    test %r8, %r8
    jz .Ltail_2

.Lvec_loop_2:
    vmovupd (%r14), %ymm0
    vmovupd -8(%r14), %ymm1
    vmovupd 8(%r14), %ymm2
    vmovupd (%r14,%r12), %ymm3
    vsubpd %r12, %r14, %rax
    vmovupd (%rax), %ymm4
    mov %rbx, %rax
    imul $8, %rax
    vmovupd (%r14,%rax), %ymm5
    vsubpd %rax, %r14, %rdx
    vmovupd (%rdx), %ymm6

    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm5, %ymm6, %ymm8
    vaddpd %ymm7, %ymm8, %ymm7

    vmovapd .Lconst6(%rip), %ymm8
    vmulpd %ymm0, %ymm8, %ymm8
    vsubpd %ymm8, %ymm7, %ymm7
    vmovapd .Lconst0125(%rip), %ymm8
    vmulpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    # Store to A
    mov %rcx, %rax
    lea (%rax,%r13), %rax
    sub %rdx, %rax               # rdx has been used as temp, use properly
    mov %r14, %rdx
    sub %rdx, %rax
    add %r14, %rax
    vmovupd %ymm7, (%rax)

    add $32, %r14
    dec %r8
    jnz .Lvec_loop_2

.Ltail_2:
    mov %r9, %r8
    and $3, %r8
    test %r8, %r8
    jz .Lnext_j_2

.Lscalar_loop_2:
    movsd (%r14), %xmm0
    movsd -8(%r14), %xmm1
    movsd 8(%r14), %xmm2
    movsd (%r14,%r12), %xmm3
    subq %r12, %rax
    movsd (%r14,%rax), %xmm4
    mov %rbx, %rax
    imul $8, %rax
    movsd (%r14,%rax), %xmm5
    subq %rax, %r14
    movsd (%r14), %xmm6

    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm2, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm4, %xmm6

    movsd .Lconst6s(%rip), %xmm7
    mulsd %xmm0, %xmm7
    subsd %xmm7, %xmm6
    movsd .Lconst0125s(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm0, %xmm6

    mov %rcx, %rax
    lea (%rax,%r13), %rax
    add %r14, %rax
    sub %rdx, %rax
    movsd %xmm6, (%rax)

    addq $8, %r14
    dec %r8
    jnz .Lscalar_loop_2

.Lnext_j_2:
    mov %rbx, %rax
    imul $8, %rax
    add %rax, %r14
    dec %r9
    jnz .Lj_loop_2

    add %r12, %r14
    dec %r10
    jnz .Li_loop_2

    # Restore rdx, rcx for next tstep (they were swapped)
    mov %rcx, %rdx
    jmp .Ltstep_loop

.Ldone:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
.Lreturn:
    ret

    .section .rodata
    .align 32
.Lconst0125:
    .double 0.125, 0.125, 0.125, 0.125
.Lconst6:
    .double 6.0, 6.0, 6.0, 6.0
.Lconst0125s:
    .double 0.125
.Lconst6s:
    .double 6.0
