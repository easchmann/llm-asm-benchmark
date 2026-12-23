.section .rodata
.align 8
.LC_INV3:
    .quad 0x3FD5555555555555  # 1.0/3.0 in double precision

.section .text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # Prologue: Save callee-saved registers
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments (System V AMD64 ABI):
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    mov %rdi, %r12        # tsteps (callee-saved)
    mov %rsi, %r13        # n (callee-saved)
    mov %rdx, %r14        # A (callee-saved)
    mov %rcx, %r15        # B (callee-saved)

    # Broadcast 1/3 to all lanes of YMM15
    vbroadcastsd .LC_INV3(%rip), %ymm15

    # Check tsteps
    test %r12, %r12
    jle .Lreturn

.Louter_loop:
    # ---------------------------------------------------------
    # Half-step 1: B[1..n-2] = (A[i-1] + A[i] + A[i+1]) / 3
    # src = %r14 (A), dst = %r15 (B)
    # ---------------------------------------------------------
    call .Linner_loop

    # ---------------------------------------------------------
    # Half-step 2: A[1..n-2] = (B[i-1] + B[i] + B[i+1]) / 3
    # src = %r15 (B), dst = %r14 (A)
    # ---------------------------------------------------------
    # Swap src/dst for second call
    mov %r14, %rax
    mov %r15, %r14
    mov %rax, %r15
    call .Linner_loop
    # Swap back to maintain %r14=A, %r15=B for next iteration / cleanup
    mov %r14, %rax
    mov %r15, %r14
    mov %rax, %r15

    dec %r12
    jnz .Louter_loop

.Lreturn:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

# ---------------------------------------------------------
# Inner loop subroutine: computes dst[1..n-2] from src
# Inputs:
#   %r14 = src (double*)
#   %r15 = dst (double*)
#   %r13 = n (long)
#   %ymm15 = 1/3 broadcast
# Clobbers: %rax, %r8, %r9, %rsi, %rdi, %ymm0-%ymm2, %xmm0
# ---------------------------------------------------------
.Linner_loop:
    mov %r14, %rsi        # src
    mov %r15, %rdi        # dst

    # Vectorized loop: process 4 doubles (32 bytes) per iteration
    # Indices 1 .. n-2 inclusive. Count = n-2.
    # Vector iterations = (n-2) / 4
    mov %r13, %rax        # n
    sub $2, %rax          # n-2
    shr $2, %rax          # (n-2) >> 2
    test %rax, %rax
    jz .Lscalar_entry     # Skip vector loop if count == 0

    # Byte offset for i=1 (8 bytes)
    mov $8, %r8

.Lvector_loop:
    # Load src[i-1 .. i+2], src[i .. i+3], src[i+1 .. i+4]
    vmovupd -8(%rsi, %r8), %ymm0
    vmovupd (%rsi, %r8), %ymm1
    vmovupd 8(%rsi, %r8), %ymm2

    # Sum: ymm0 = ymm0 + ymm1 + ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0

    # Multiply by 1/3
    vmulpd %ymm15, %ymm0, %ymm0

    # Store to dst[i .. i+3]
    vmovupd %ymm0, (%rdi, %r8)

    add $32, %r8          # Advance 4 elements (32 bytes)
    dec %rax
    jnz .Lvector_loop

.Lscalar_entry:
    # Scalar remainder loop for remaining (n-2) % 4 elements
    # Calculate end offset (byte offset of element n-2)
    # end_offset = (n - 2) * 8 = n*8 - 16
    mov %r13, %r9         # n
    shl $3, %r9           # n * 8
    sub $16, %r9          # (n-2)*8

    # %r8 holds current byte offset (starts at 8, or after vector loop)
    # Unsigned comparison: if current > end, skip
    cmp %r8, %r9
    ja .Linner_done       # CF=0 and ZF=0 -> %r8 > %r9 (unsigned)

.Lscalar_loop:
    # Load src[i-1], src[i], src[i+1]
    vmovsd -8(%rsi, %r8), %xmm0
    vaddsd (%rsi, %r8), %xmm0, %xmm0
    vaddsd 8(%rsi, %r8), %xmm0, %xmm0

    # Multiply by 1/3 (low lane of ymm15)
    vmulsd %xmm15, %xmm0, %xmm0

    # Store dst[i]
    vmovsd %xmm0, (%rdi, %r8)

    add $8, %r8           # Next element
    cmp %r8, %r9
    jbe .Lscalar_loop     # Continue while %r8 <= %r9 (unsigned)

.Linner_done:
    ret

.size jacobi1d, .-jacobi1d
