.section .rodata
.align 8
c_0_125: .double 0.125
c_0_25:  .double 0.25

.section .text
.globl heat3d
.type heat3d, @function

# Macro for one pass of the heat3d kernel.
# Input: rdi = src base pointer, rsi = dst base pointer
# Uses: rbx = n, rbp = stride_i (in bytes)
# Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0-xmm8
.macro DO_PASS
    # Load constants
    movsd   c_0_125(%rip), %xmm7
    movsd   c_0_25(%rip),  %xmm8

    # Initialize i-loop: src_i_base = src_base + stride_i, dst_i_base = dst_base + stride_i
    mov     %rdi, %rax          # src_i_base
    mov     %rsi, %rcx          # dst_i_base
    add     %rbp, %rax
    add     %rbp, %rcx
    mov     %rbx, %r8           # i counter = n
    sub     $2, %r8             # n-2

1\%=:   # i_loop
    test    %r8, %r8
    jz      2\%=

    # Initialize j-loop for this i
    mov     %rax, %rdx          # src_j_base = src_i_base
    mov     %rcx, %rsi          # dst_j_base = dst_i_base
    lea     (%rdx,%rbx,8), %rdx # j=1: + n*8 bytes
    lea     (%rsi,%rbx,8), %rsi
    mov     %rbx, %r9           # j counter = n
    sub     $2, %r9             # n-2

3\%=:   # j_loop
    test    %r9, %r9
    jz      4\%=

    # Initialize k-loop for this j
    mov     $1, %r10            # k index = 1
    mov     %rbx, %r11
    dec     %r11                # r11 = n-1 (loop limit)

5\%=:   # k_loop
    # Load center and six neighbors
    movsd   (%rdx,%r10,8), %xmm0                 # center
    movsd   (%rax,%rbp,1,%r10,8), %xmm1          # i+1
    movsd   (%rax,-%rbp,1,%r10,8), %xmm2         # i-1
    movsd   (%rdx,%rbx,8,%r10,8), %xmm3          # j+1
    movsd   (%rdx,-%rbx,8,%r10,8), %xmm4         # j-1
    movsd   8(%rdx,%r10,8), %xmm5                # k+1
    movsd   -8(%rdx,%r10,8), %xmm6               # k-1

    # sum_neighbors = i+1 + i-1 + j+1 + j-1 + k+1 + k-1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    # result = 0.125 * sum_neighbors + 0.25 * center
    mulsd   %xmm7, %xmm1
    mulsd   %xmm8, %xmm0
    addsd   %xmm1, %xmm0

    # Store result
    movsd   %xmm0, (%rsi,%r10,8)

    # Next k
    inc     %r10
    cmp     %r11, %r10
    jl      5\%\

4\%=:   # end k_loop
    # Next j
    lea     (%rdx,%rbx,8), %rdx
    lea     (%rsi,%rbx,8), %rsi
    dec     %r9
    jnz     3\%\

2\%=:   # end j_loop
    # Next i
    add     %rbp, %rax
    add     %rbp, %rcx
    dec     %r8
    jnz     1\%\

.endm

heat3d:
    # Prologue: save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov     %rsi, %rbx            # n
    mov     %rax, %rbx
    mul     %rbx                  # rax = n*n
    shl     $3, %rax              # stride_i in bytes
    mov     %rax, %rbp            # rbp = stride_i_bytes

    mov     %rdx, %r12            # A base
    mov     %rcx, %r13            # B base
    mov     %rdi, %r14            # tsteps

.time_loop:
    # Pass 1: A -> B
    mov     %r12, %rdi
    mov     %r13, %rsi
    DO_PASS

    # Pass 2: B -> A
    mov     %r13, %rdi
    mov     %r12, %rsi
    DO_PASS

    dec     %r14
    jnz     .time_loop

    # Epilogue: restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size heat3d, .-heat3d
