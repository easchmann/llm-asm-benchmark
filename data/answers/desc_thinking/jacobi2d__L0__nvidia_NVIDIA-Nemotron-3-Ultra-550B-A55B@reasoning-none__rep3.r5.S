.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq %rdi, %r12       # %r12 = tsteps (loop counter)
    movq %rsi, %r13       # %r13 = n (preserved)
    movq %rdx, %r14       # %r14 = A base pointer
    movq %rcx, %r15       # %r15 = B base pointer

    # Early exit if n < 3 (no interior points)
    cmpq $3, %r13
    jl .Lexit

    # Precompute constants
    movq %r13, %r8        # %r8 = n
    shlq $3, %r8          # %r8 = stride = n * 8 (bytes)
    movq %r13, %rbx
    decq %rbx             # %rbx = n - 1 (outer loop limit: i < n-1)
    movq %r13, %rbp
    subq $4, %rbp         # %rbp = n - 4 (vector loop limit: j < n-4)
    movq %r13, %r11
    subq $2, %r11         # %r11 = n - 2 (last interior column index)

    # Broadcast 0.2 to all lanes of %ymm0
    vmovsd .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

.Louter_loop:
    decq %r12
    js .Lexit             # if tsteps < 0, exit

    # ==========================================
    # Kernel 1: A -> B
    # ==========================================
    # Initialize row pointers for i=1
    leaq (%r14,%r8), %rsi     # %rsi = A + 1*stride (row i=1)
    leaq (%r15,%r8), %rdi     # %rdi = B + 1*stride (row i=1)
    movq %r14, %r10           # %r10 = A + 0*stride (row i-1=0)
    leaq (%r14,%r8,2), %r9    # %r9  = A + 2*stride (row i+1=2)

    movq $1, %rax             # %rax = i = 1
.Li_loop1:
    # Vectorized inner loop over j
    movq $1, %rdx             # %rdx = j = 1
    cmpq %rbp, %rdx
    jge .Lrem_loop1_start     # skip vector loop if n-4 <= 1 (i.e., n <= 4)

.Lj_loop1:
    vmovupd (%rsi,%rdx,8), %ymm1      # center A[i][j..j+3]
    vmovupd -8(%rsi,%rdx,8), %ymm2    # left   A[i][j-1..j+2]
    vmovupd 8(%rsi,%rdx,8), %ymm3     # right  A[i][j+1..j+4]
    vmovupd (%r10,%rdx,8), %ymm4      # up     A[i-1][j..j+3]
    vmovupd (%r9,%rdx,8), %ymm5       # down   A[i+1][j..j+3]

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1        # * 0.2

    vmovupd %ymm1, (%rdi,%rdx,8)      # store to B[i][j..j+3]

    addq $4, %rdx
    cmpq %rbp, %rdx
    jl .Lj_loop1

.Lrem_loop1_start:
    # Scalar remainder loop for j from %rdx to %r11 (n-2)
    cmpq %r11, %rdx
    jg .Li_inc1

.Lrem_loop1:
    vmovsd (%rsi,%rdx,8), %xmm1
    vmovsd -8(%rsi,%rdx,8), %xmm2
    vmovsd 8(%rsi,%rdx,8), %xmm3
    vmovsd (%r10,%rdx,8), %xmm4
    vmovsd (%r9,%rdx,8), %xmm5
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rdx,8)
    incq %rdx
    cmpq %r11, %rdx
    jle .Lrem_loop1

.Li_inc1:
    # Advance row pointers for next i
    addq %r8, %rsi
    addq %r8, %rdi
    addq %r8, %r10
    addq %r8, %r9
    incq %rax
    cmpq %rbx, %rax
    jl .Li_loop1          # while i < n-1

    # ==========================================
    # Kernel 2: B -> A
    # ==========================================
    # Initialize row pointers for i=1 (swapped A/B)
    leaq (%r15,%r8), %rsi     # %rsi = B + 1*stride
    leaq (%r14,%r8), %rdi     # %rdi = A + 1*stride
    movq %r15, %r10           # %r10 = B + 0*stride
    leaq (%r15,%r8,2), %r9    # %r9  = B + 2*stride

    movq $1, %rax             # %rax = i = 1
.Li_loop2:
    movq $1, %rdx             # %rdx = j = 1
    cmpq %rbp, %rdx
    jge .Lrem_loop2_start

.Lj_loop2:
    vmovupd (%rsi,%rdx,8), %ymm1
    vmovupd -8(%rsi,%rdx,8), %ymm2
    vmovupd 8(%rsi,%rdx,8), %ymm3
    vmovupd (%r10,%rdx,8), %ymm4
    vmovupd (%r9,%rdx,8), %ymm5

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%rdi,%rdx,8)

    addq $4, %rdx
    cmpq %rbp, %rdx
    jl .Lj_loop2

.Lrem_loop2_start:
    cmpq %r11, %rdx
    jg .Li_inc2

.Lrem_loop2:
    vmovsd (%rsi,%rdx,8), %xmm1
    vmovsd -8(%rsi,%rdx,8), %xmm2
    vmovsd 8(%rsi,%rdx,8), %xmm3
    vmovsd (%r10,%rdx,8), %xmm4
    vmovsd (%r9,%rdx,8), %xmm5
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rdx,8)
    incq %rdx
    cmpq %r11, %rdx
    jle .Lrem_loop2

.Li_inc2:
    addq %r8, %rsi
    addq %r8, %rdi
    addq %r8, %r10
    addq %r8, %r9
    incq %rax
    cmpq %rbx, %rax
    jl .Li_loop2

    jmp .Louter_loop

.Lexit:
    # Epilogue: restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.LC0:
    .long 0x33333333
    .long 0x3fc99999  # 0.2 as double

.section .text
.size jacobi2d, . - jacobi2d
