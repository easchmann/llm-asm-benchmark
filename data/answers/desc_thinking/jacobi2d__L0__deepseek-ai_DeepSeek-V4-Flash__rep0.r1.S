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

    # Inner loop limits: 1 to n-2 inclusive
    # For each row i from 1 to n-2
    # For each column j from 1 to n-2

    # We'll process rows one at a time in the outer loop
    
outer_tsteps:
    cmpq $0, %r12
    je done

    # Phase 1: compute B from A
    movq $1, %r8              # i = 1
L1_outer:
    cmpq %r13, %r8
    jge L1_done
    # Check i < n-1
    movq %r13, %rax
    subq $1, %rax
    cmpq %rax, %r8
    jge L1_done

    # Compute base pointers for this row
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %r9      # A[i*n] in r9
    leaq (%r15,%rax,8), %r10     # B[i*n] in r10

    # Vectorized processing of interior elements (j from 1 to n-2)
    movq $1, %r11             # j = 1
    movq %r13, %rax
    subq $2, %rax             # n-2 (last interior index)

    # Process in chunks of 4
    cmpq $4, %rax
    jl L1_scalar

L1_vec_loop:
    movq %r11, %rcx
    imulq $8, %rcx
    addq %r9, %rcx           # A[i*n + j] address in rcx
    movq %r11, %rdx
    imulq $8, %rdx
    addq %r10, %rdx          # B[i*n + j] address in rdx
    
    # Load A[i,j..j+3], A[i,j-1..j+2], A[i,j+1..j+4], A[i+1,j..j+3], A[i-1,j..j+3]
    vmovupd (%rcx), %ymm0          # A[i,j..j+3]
    vmovupd -8(%rcx), %ymm1        # A[i,j-1..j+2]
    vmovupd 8(%rcx), %ymm2         # A[i,j+1..j+4]
    
    # Compute A[(i+1)*n + j]
    movq %r8, %rax
    addq $1, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %rcx_tmp
    addq %r11, %rcx_tmp
    vmovupd (%rcx_tmp), %ymm3
    
    # Compute A[(i-1)*n + j]
    movq %r8, %rax
    subq $1, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %rcx_tmp
    addq %r11, %rcx_tmp
    vmovupd (%rcx_tmp), %ymm4

    # Sum all five
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmovapd .L20(%rip), %ymm5
    vmulpd %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%rdx)

    addq $4, %r11
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %r11
    jle L1_vec_loop

L1_scalar:
    # Process remaining elements (if any)
L1_scalar_loop:
    cmpq %rax, %r11
    jg L1_scalar_done
    movq %r11, %rcx
    imulq $8, %rcx
    addq %r9, %rcx           # A[i*n + j]
    movq %r11, %rdx
    imulq $8, %rdx
    addq %r10, %rdx          # B[i*n + j]
    
    vmovsd (%rcx), %xmm0
    vmovsd -8(%rcx), %xmm1
    vmovsd 8(%rcx), %xmm2
    
    # A[(i+1)*n + j]
    movq %r8, %rax
    addq $1, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %rcx_tmp
    addq %r11, %rcx_tmp
    vmovsd (%rcx_tmp), %xmm3
    
    # A[(i-1)*n + j]
    movq %r8, %rax
    subq $1, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %rcx_tmp
    addq %r11, %rcx_tmp
    vmovsd (%rcx_tmp), %xmm4

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmovapd .L20(%rip), %xmm5
    vmulsd %xmm5, %xmm0, %xmm0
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
    cmpq %r13, %r8
    jge L2_done
    movq %r13, %rax
    subq $1, %rax
    cmpq %rax, %r8
    jge L2_done

    # Compute base pointers for this row
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r9      # B[i*n]
    leaq (%r14,%rax,8), %r10     # A[i*n]

    movq $1, %r11
    movq %r13, %rax
    subq $2, %rax

    cmpq $4, %rax
    jl L2_scalar

L2_vec_loop:
    movq %r11, %rcx
    imulq $8, %rcx
    addq %r9, %rcx           # B[i*n + j]
    movq %r11, %rdx
    imulq $8, %rdx
    addq %r10, %rdx          # A[i*n + j]

    vmovupd (%rcx), %ymm0
    vmovupd -8(%rcx), %ymm1
    vmovupd 8(%rcx), %ymm2
    
    # B[(i+1)*n + j]
    movq %r8, %rax
    addq $1, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rcx_tmp
    addq %r11, %rcx_tmp
    vmovupd (%rcx_tmp), %ymm3
    
    # B[(i-1)*n + j]
    movq %r8, %rax
    subq $1, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rcx_tmp
    addq %r11, %rcx_tmp
    vmovupd (%rcx_tmp), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    vmovapd .L20(%rip), %ymm5
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)

    addq $4, %r11
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %r11
    jle L2_vec_loop

L2_scalar:
L2_scalar_loop:
    cmpq %rax, %r11
    jg L2_scalar_done
    movq %r11, %rcx
    imulq $8, %rcx
    addq %r9, %rcx           # B[i*n + j]
    movq %r11, %rdx
    imulq $8, %rdx
    addq %r10, %rdx          # A[i*n + j]

    vmovsd (%rcx), %xmm0
    vmovsd -8(%rcx), %xmm1
    vmovsd 8(%rcx), %xmm2
    
    # B[(i+1)*n + j]
    movq %r8, %rax
    addq $1, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rcx_tmp
    addq %r11, %rcx_tmp
    vmovsd (%rcx_tmp), %xmm3
    
    # B[(i-1)*n + j]
    movq %r8, %rax
    subq $1, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rcx_tmp
    addq %r11, %rcx_tmp
    vmovsd (%rcx_tmp), %xmm4

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmovapd .L20(%rip), %xmm5
    vmulsd %xmm5, %xmm0, %xmm0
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
