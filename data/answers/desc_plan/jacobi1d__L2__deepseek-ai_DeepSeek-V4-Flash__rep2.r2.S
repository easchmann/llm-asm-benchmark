.globl jacobi1d
.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi1d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq  %rdi, %r14        # r14 = tsteps
    movq  %rsi, %rbx        # rbx = n
    movq  %rdx, %r12        # r12 = A
    movq  %rcx, %r13        # r13 = B

    # interior count = n - 2
    leaq  -2(%rbx), %r15    # r15 = n - 2

    # vec_count = (n-2) / 4, rem = (n-2) % 4
    movq  %r15, %rax
    movq  %rax, %rdx
    shrq  $2, %rdx          # rdx = vec_count
    movq  %rdx, %r8         # r8  = vec_count
    andq  $3, %rax          # rax = rem

    # vector of 3.0 (for division)
    movsd .LC0(%rip), %xmm7
    vbroadcastsd %xmm7, %ymm7   # ymm7 = [3.0]*4

    # Outer loop
    testq %r14, %r14
    jz    .Lend

.Louter:
    # ----- Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 -----
    # Source: A (r12), Dest: B (r13)
    
    # Vector loop for Phase 1
    movq  %r8, %r9          # r9 = vec_count
    testq %r9, %r9
    jz    .Lscalar1
    
    leaq  8(%r12), %r10     # r10 = &A[1]
    leaq  8(%r13), %r11     # r11 = &B[1]
    
.Lvec1:
    vmovupd -8(%r10), %ymm0   # A[i-1..i+2]
    vmovupd   (%r10), %ymm1   # A[i..i+3]
    vmovupd  8(%r10), %ymm2   # A[i+1..i+4]
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)     # B[i..i+3]
    
    addq $32, %r10
    addq $32, %r11
    decq  %r9
    jnz   .Lvec1

.Lscalar1:
    # Scalar remainder for Phase 1
    movq  %r15, %rax
    andq  $3, %rax          # rax = rem
    testq %rax, %rax
    jz    .Lphase2
    
    # Compute start positions for remainder
    movq  %r8, %rcx
    imulq $32, %rcx, %rcx   # rcx = vec_count * 32 bytes
    leaq  8(%r12), %r10
    addq  %rcx, %r10        # r10 = &A[1 + 4*vec_count]
    leaq  8(%r13), %r11
    addq  %rcx, %r11        # r11 = &B[1 + 4*vec_count]
    
.Lscalar_loop1:
    movsd -8(%r10), %xmm0
    addsd   (%r10), %xmm0
    addsd  8(%r10), %xmm0
    divsd  .LC0(%rip), %xmm0
    movsd  %xmm0, (%r11)
    addq   $8, %r10
    addq   $8, %r11
    decq   %rax
    jnz    .Lscalar_loop1

.Lphase2:
    # ----- Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 -----
    # Source: B (r13), Dest: A (r12)
    
    # Vector loop for Phase 2
    movq  %r8, %r9          # r9 = vec_count
    testq %r9, %r9
    jz    .Lscalar2
    
    leaq  8(%r13), %r10     # r10 = &B[1]
    leaq  8(%r12), %r11     # r11 = &A[1]
    
.Lvec2:
    vmovupd -8(%r10), %ymm0   # B[i-1..i+2]
    vmovupd   (%r10), %ymm1   # B[i..i+3]
    vmovupd  8(%r10), %ymm2   # B[i+1..i+4]
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)     # A[i..i+3]
    
    addq $32, %r10
    addq $32, %r11
    decq  %r9
    jnz   .Lvec2

.Lscalar2:
    # Scalar remainder for Phase 2
    movq  %r15, %rax
    andq  $3, %rax          # rax = rem
    testq %rax, %rax
    jz    .Louter_done
    
    # Compute start positions for remainder
    movq  %r8, %rcx
    imulq $32, %rcx, %rcx   # rcx = vec_count * 32 bytes
    leaq  8(%r13), %r10
    addq  %rcx, %r10        # r10 = &B[1 + 4*vec_count]
    leaq  8(%r12), %r11
    addq  %rcx, %r11        # r11 = &A[1 + 4*vec_count]
    
.Lscalar_loop2:
    movsd -8(%r10), %xmm0
    addsd   (%r10), %xmm0
    addsd  8(%r10), %xmm0
    divsd  .LC0(%rip), %xmm0
    movsd  %xmm0, (%r11)
    addq   $8, %r10
    addq   $8, %r11
    decq   %rax
    jnz    .Lscalar_loop2

.Louter_done:
    decq  %r14
    jnz   .Louter

.Lend:
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

.section .rodata
.LC0:
    .double 3.0
