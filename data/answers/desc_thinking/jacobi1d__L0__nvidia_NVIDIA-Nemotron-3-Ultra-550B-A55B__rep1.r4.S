.section .rodata
.align 32
.LC_INV3:
    .quad 0x3FD5555555555555  # 1.0/3.0 in double precision

.section .text
.globl jacobi1d
.type jacobi1d, @function

# Macro for inner loop computation: dst[1..n-2] = (src[i-1]+src[i]+src[i+1])/3
# Arguments: %0 = src register, %1 = dst register
.macro INNER_LOOP src dst
    mov \src, %rsi            # src pointer
    mov \dst, %rdi            # dst pointer
    
    # Vectorized loop: process 4 doubles per iteration
    mov %r13, %rax            # n
    sub $2, %rax              # n-2
    shr $2, %rax              # (n-2)/4
    test %rax, %rax
    jz 99f                    # Skip vector loop if count == 0
    
    mov $8, %r8               # Byte offset for i=1
    
1:  # Vector loop
    vmovupd -8(%rsi, %r8), %ymm0   # src[i-1..i+2]
    vmovupd (%rsi, %r8), %ymm1     # src[i..i+3]
    vmovupd 8(%rsi, %r8), %ymm2    # src[i+1..i+4]
    
    vaddpd %ymm1, %ymm0, %ymm0     # sum first two
    vaddpd %ymm2, %ymm0, %ymm0     # add third
    vmulpd %ymm15, %ymm0, %ymm0    # multiply by 1/3
    vmovupd %ymm0, (%rdi, %r8)     # store to dst[i..i+3]
    
    add $32, %r8                   # Next 4 elements (32 bytes)
    dec %rax
    jnz 1b
    
99: # Scalar remainder loop
    # end_offset = (n-2)*8
    mov %r13, %r9
    shl $3, %r9
    sub $16, %r9
    
    cmp %r8, %r9
    ja 2f                         # Skip if no remainder
    
3:  # Scalar loop
    vmovsd -8(%rsi, %r8), %xmm0   # src[i-1]
    vaddsd (%rsi, %r8), %xmm0, %xmm0  # +src[i]
    vaddsd 8(%rsi, %r8), %xmm0, %xmm0 # +src[i+1]
    vmulsd %xmm15, %xmm0, %xmm0      # *1/3
    vmovsd %xmm0, (%rdi, %r8)        # dst[i]
    
    add $8, %r8
    cmp %r8, %r9
    jbe 3b
    
2:
.endm

jacobi1d:
    # Prologue: Save callee-saved registers
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments (System V AMD64 ABI):
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    mov %rdi, %r12        # tsteps
    mov %rsi, %r13        # n
    mov %rdx, %r14        # A
    mov %rcx, %r15        # B
    
    # Broadcast 1/3 to all lanes of YMM15
    vbroadcastsd .LC_INV3(%rip), %ymm15
    
    # Check tsteps
    test %r12, %r12
    jle .Lreturn
    
.Louter_loop:
    # Half-step 1: B[1..n-2] = (A[i-1] + A[i] + A[i+1]) / 3
    INNER_LOOP %r14, %r15   # src=A, dst=B
    
    # Half-step 2: A[1..n-2] = (B[i-1] + B[i] + B[i+1]) / 3
    INNER_LOOP %r15, %r14   # src=B, dst=A
    
    dec %r12
    jnz .Louter_loop
    
.Lreturn:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size jacobi1d, .-jacobi1d
