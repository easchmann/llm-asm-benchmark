.section .text
.global mvt
.type mvt, @function
mvt:
    # Save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Move arguments to callee-saved registers
    mov     %rdi, %rbx        # n
    mov     %rsi, %r12        # x1
    mov     %rdx, %r13        # x2
    mov     %rcx, %r14        # y_1
    mov     %r8,  %r15        # y_2
    mov     %r9,  %rbp        # A

    # Precompute row stride in bytes (n * 8)
    mov     %rbx, %r10
    shl     $3, %r10          # %r10 = n * 8

    # Precompute vector loop limit (largest multiple of 4 <= n)
    mov     %rbx, %r11
    and     $-4, %r11         # %r11 = n & ~3

    ########################################
    # Loop 1: x1 += A * y_1
    ########################################
    xor     %rdi, %rdi        # i = 0
.loop1_outer:
    cmp     %rbx, %rdi
    jge     .loop1_done

    # Zero vector accumulator (ymm3) and scalar accumulator (xmm4)
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm4, %xmm4, %xmm4

    # Row base address: A + i * n * 8
    lea     (%rbp,%rdi,8), %rax   # %rax = %rbp + %rdi * 8? Wait: %r10 = n*8, so row base = %rbp + %rdi * %r10
    # Correction: row base = A + i * (n*8) = %rbp + %rdi * %r10
    lea     (%rbp,%rdi,%r10), %rax

    xor     %rsi, %rsi        # j = 0

    # Vectorized inner loop (4 doubles per iteration)
.loop1_vec:
    cmp     %r11, %rsi
    jge     .loop1_scalar

    vmovupd (%r14,%rsi,8), %ymm0        # load y_1[j:j+4]
    vmovupd (%rax,%rsi,8), %ymm1        # load A[i, j:j+4]
    vmulpd  %ymm0, %ymm1, %ymm2         # multiply
    vaddpd  %ymm2, %ymm3, %ymm3         # accumulate

    add     $4, %rsi
    jmp     .loop1_vec

    # Scalar remainder loop
.loop1_scalar:
    cmp     %rbx, %rsi
    jge     .loop1_hsum

    movsd   (%r14,%rsi,8), %xmm5        # y_1[j]
    mulsd   (%rax,%rsi,8), %xmm5        # * A[i,j]
    addsd   %xmm5, %xmm4                # scalar sum
    inc     %rsi
    jmp     .loop1_scalar

    # Horizontal sum of vector accumulator + scalar remainder
.loop1_hsum:
    vextractf128 $1, %ymm3, %xmm5       # high 128 bits
    vaddpd  %xmm3, %xmm5, %xmm5         # add low 128 bits
    vhaddpd %xmm5, %xmm5, %xmm5         # horizontal add -> sum in low 64 bits
    addsd   %xmm4, %xmm5                # add scalar remainder

    # Update x1[i]
    addsd   (%r12,%rdi,8), %xmm5
    movsd   %xmm5, (%r12,%rdi,8)

    inc     %rdi
    jmp     .loop1_outer

.loop1_done:

    ########################################
    # Loop 2: x2 += A^T * y_2
    ########################################
    xor     %rdi, %rdi        # j = 0
.loop2_outer:
    cmp     %rbx, %rdi
    jge     .loop2_done

    # Broadcast y_2[j] to all lanes of ymm4
    vmovsd  (%r15,%rdi,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Row base address: A + j * n * 8
    lea     (%rbp,%rdi,%r10), %rax

    xor     %rsi, %rsi        # i = 0

    # Vectorized inner loop over i (contiguous access)
.loop2_vec:
    cmp     %r11, %rsi
    jge     .loop2_scalar

    vmovupd (%r13,%rsi,8), %ymm0        # load x2[i:i+4]
    vmovupd (%rax,%rsi,8), %ymm1        # load A[j, i:i+4]
    vmulpd  %ymm4, %ymm1, %ymm1         # multiply by y_2[j]
    vaddpd  %ymm1, %ymm0, %ymm0         # add to x2
    vmovupd %ymm0, (%r13,%rsi,8)        # store

    add     $4, %rsi
    jmp     .loop2_vec

    # Scalar remainder loop
.loop2_scalar:
    cmp     %rbx, %rsi
    jge     .loop2_next_j

    movsd   (%rax,%rsi,8), %xmm5        # A[j, i]
    mulsd   %xmm4, %xmm5                # * y_2[j] (low 64 bits of xmm4)
    addsd   (%r13,%rsi,8), %xmm5        # + x2[i]
    movsd   %xmm5, (%r13,%rsi,8)

    inc     %rsi
    jmp     .loop2_scalar

.loop2_next_j:
    inc     %rdi
    jmp     .loop2_outer

.loop2_done:

    # Avoid AVX-SSE transition penalty
    vzeroupper

    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size mvt, .-mvt
