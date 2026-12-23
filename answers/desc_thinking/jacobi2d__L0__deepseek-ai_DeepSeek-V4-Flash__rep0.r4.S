.globl jacobi2d

.text

# void jacobi2d(long tsteps, long n, double *A, double *B)
# Arguments:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi2d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack

    movq %rdi, %r12        # tsteps
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # B

    # Compute n * 8 (bytes per row)
    imulq $8, %r13, %rbx   # rbx = n * 8 (bytes per row)

    # Last interior index = n-2
    movq %r13, %rax
    subq $2, %rax
    movq %rax, %r10        # r10 = n-2 (last interior index)

outer_tsteps:
    cmpq $0, %r12
    je done

    # Phase 1: compute B from A
    movq $1, %r8              # i = 1
L1_outer:
    cmpq %r10, %r8
    jg L1_done

    # Compute base pointers for this row
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %r9      # A[i*n] in r9
    leaq (%r15,%rax,8), %rdi     # B[i*n] in rdi (using rdi since we don't need it)

    # Set up for inner loop: j from 1 to n-2
    movq $1, %r11             # j = 1
    
    # If n-2 < 4, use scalar
    cmpq $4, %r10
    jl L1_scalar

L1_vec_loop:
    # Ensure we don't go past n-2
    cmpq %r10, %r11
    jg L1_scalar_done_check

    # Check if we have at least 4 more elements (j+3 <= n-2)
    movq %r10, %rax
    subq $3, %rax
    cmpq %rax, %r11
    jg L1_scalar

    # Process 4 elements at once starting at j
    movq %r11, %rcx
    imulq $8, %rcx
    leaq (%r9,%rcx), %rcx          # A[i*n + j] address in rcx
    movq %r11, %rdx
    imulq $8, %rdx
    leaq (%rdi,%rdx), %rdx         # B[i*n + j] address in rdx
    
    # Load A[i,j..j+3], A[i,j-1..j+2], A[i,j+1..j+4}
    vmovupd (%rcx), %ymm0          # A[i,j..j+3]
    vmovupd -8(%rcx), %ymm1        # A[i,j-1..j+2]
    vmovupd 8(%rcx), %ymm2         # A[i,j+1..j+4]
    
    # Compute A[(i+1)*n + j] address
    movq %r8, %rax
    addq $1, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %rsi
    leaq (%rsi,%r11,8), %rsi
    vmovupd (%rsi), %ymm3
    
    # Compute A[(i-1)*n + j] address
    movq %r8, %rax
    subq $1, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %rsi
    leaq (%rsi,%r11,8), %rsi
    vmovupd (%rsi), %ymm4

    # Sum all five
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd .L20(%rip), %ymm0, %ymm0

    vmovupd %ymm0, (%rdx)

    addq $4, %r11
    jmp L1_vec_loop

L1_scalar_done_check:
    # Already handled in loop condition
    jmp L1_scalar_start

L1_scalar:
L1_scalar_start:
L1_scalar_loop:
    cmpq %r10, %r11
    jg L1_scalar_done
    movq %r11, %rcx
    imulq $8, %rcx
    leaq (%r9,%rcx), %rcx          # A[i*n + j]
    movq %r11, %rdx
    imulq $8, %rdx
    leaq (%rdi,%rdx), %rdx         # B[i*n + j]
    
    vmovsd (%rcx), %xmm0
    vmovsd -8(%rcx), %xmm1
    vmovsd 8(%rcx), %xmm2
    
    # A[(i+1)*n + j]
    movq %r8, %rax
    addq $1, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %rsi
    leaq (%rsi,%r11,8), %rsi
    vmovsd (%rsi), %xmm3
    
    # A[(i-1)*n + j]
    movq %r8, %rax
    subq $1, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %rsi
    leaq (%rsi,%r11,8), %rsi
    vmovsd (%rsi), %xmm4

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd .L20(%rip), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)

    incq %r11
    jmp L1_scalar_loop
L1_scalar_done:

    incq %r8
    jmp L1_outer

L1_done:

    # Phase 2: compute A from B
    movq $1, %r8              # i = 1
L2_outer:
    cmpq %r10, %r8
    jg L2_done

    # Compute base pointers for this row
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r9      # B[i*n]
    leaq (%r14,%rax,8), %rdi     # A[i*n]

    movq $1, %r11
    cmpq $4, %r10
    jl L2_scalar

L2_vec_loop:
    cmpq %r10, %r11
    jg L2_scalar_done_check

    movq %r10, %rax
    subq $3, %rax
    cmpq %rax, %r11
    jg L2_scalar

    movq %r11, %rcx
    imulq $8, %rcx
    leaq (%r9,%rcx), %rcx          # B[i*n + j]
    movq %r11, %rdx
    imulq $8, %rdx
    leaq (%rdi,%rdx), %rdx         # A[i*n + j]

    vmovupd (%rcx), %ymm0
    vmovupd -8(%rcx), %ymm1
    vmovupd 8(%rcx), %ymm2
    
    # B[(i+1)*n + j]
    movq %r8, %rax
    addq $1, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rsi
    leaq (%rsi,%r11,8), %rsi
    vmovupd (%rsi), %ymm3
    
    # B[(i-1)*n + j]
    movq %r8, %rax
    subq $1, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rsi
    leaq (%rsi,%r11,8), %rsi
    vmovupd (%rsi), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    vmulpd .L20(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)

    addq $4, %r11
    jmp L2_vec_loop

L2_scalar_done_check:
    jmp L2_scalar_start

L2_scalar:
L2_scalar_start:
L2_scalar_loop:
    cmpq %r10, %r11
    jg L2_scalar_done
    movq %r11, %rcx
    imulq $8, %rcx
    leaq (%r9,%rcx), %rcx          # B[i*n + j]
    movq %r11, %rdx
    imulq $8, %rdx
    leaq (%rdi,%rdx), %rdx         # A[i*n + j]

    vmovsd (%rcx), %xmm0
    vmovsd -8(%rcx), %xmm1
    vmovsd 8(%rcx), %xmm2
    
    # B[(i+1)*n + j]
    movq %r8, %rax
    addq $1, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rsi
    leaq (%rsi,%r11,8), %rsi
    vmovsd (%rsi), %xmm3
    
    # B[(i-1)*n + j]
    movq %r8, %rax
    subq $1, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rsi
    leaq (%rsi,%r11,8), %rsi
    vmovsd (%rsi), %xmm4

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd .L20(%rip), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)

    incq %r11
    jmp L2_scalar_loop
L2_scalar_done:

    incq %r8
    jmp L2_outer

L2_done:

    decq %r12
    jmp outer_tsteps

done:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 32
.L20:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2
