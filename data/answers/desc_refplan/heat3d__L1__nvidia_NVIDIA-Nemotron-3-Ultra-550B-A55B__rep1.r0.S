.section .rodata
.align 32
c_0_125:
    .double 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp                 # space for vector_end_k and n_minus_1

    # Arguments: tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx
    # Half-steps = 2 * tsteps
    shl     $1, %rdi                  # %rdi = 2 * tsteps

    # Precompute constants
    lea     (%rsi,%rsi,7), %r13       # %r13 = 8 * n
    mov     %r13, %r15
    imul    %rsi, %r15                # %r15 = 8 * n * n

    # vector_end_k = 1 + ((n-2) & -4)
    mov     %rsi, %r11
    sub     $2, %r11
    and     $-4, %r11
    add     $1, %r11
    mov     %r11, (%rsp)              # store vector_end_k

    # n_minus_1 = n - 1
    lea     -1(%rsi), %r11
    mov     %r11, 8(%rsp)             # store n_minus_1

    # Load 0.125 into ymm15
    vbroadcastsd c_0_125(%rip), %ymm15

    # Half-step loop
half_step_loop:
    mov     $1, %r8                   # i = 1
    mov     %rsi, %r12                # i_times_n = n

i_loop:
    mov     $1, %r9                   # j = 1

j_loop:
    # Compute source line pointer: rax = source + 8 * ((i*n + j) * n)
    lea     (%r12,%r9), %rax          # i*n + j
    imul    %r13, %rax                # (i*n + j) * 8*n
    add     %rdx, %rax                # source line pointer

    # Compute dest line pointer: r14 = dest + same offset
    lea     (%r12,%r9), %r14
    imul    %r13, %r14
    add     %rcx, %r14                # dest line pointer

    # Neighbour line pointers
    lea     -1(%rsi), %r11            # we'll use r11 for n_minus_1 later, but first need vector_end_k
    mov     (%rsp), %r11              # load vector_end_k
    lea     (%rax,%r15), %rbp         # i+1 line
    lea     (%rax,%r15,1), %rbx       # i-1 line (using lea with -%r15 would be better)
    sub     %r15, %rbx                # rbx = rax - r15

    mov     $1, %r10                  # k = 1

vector_k_loop:
    cmp     %r11, %r10
    jge     scalar_k_loop

    # Vector computation for 4 elements at k = r10
    vmovupd (%rax,%r10,8), %ymm7          # centre c
    vmovupd (%rbp,%r10,8), %ymm1          # i+1
    vmovupd (%rbx,%r10,8), %ymm2          # i-1
    vmovupd (%rax,%r13,%r10,8), %ymm3     # j+1
    vmovupd (%rax,%r13,1,%r10,8), %ymm4   # j-1 (rax - r13 + 8*r10)
    sub     %r13, %rax                    # temporarily adjust rax to rax - r13 for j-1 load
    vmovupd (%rax,%r10,8), %ymm4
    add     %r13, %rax                    # restore rax
    vmovupd 8(%rax,%r10,8), %ymm5         # k+1 (address = rax + 8*(k+1))
    vmovupd -8(%rax,%r10,8), %ymm6        # k-1 (address = rax + 8*(k-1))

    vaddpd  %ymm2, %ymm1                  # i+1 + i-1
    vaddpd  %ymm4, %ymm3                  # j+1 + j-1
    vaddpd  %ymm6, %ymm5                  # k+1 + k-1

    vaddpd  %ymm7, %ymm7, %ymm0           # 2*c

    vsubpd  %ymm0, %ymm1                  # d_i
    vsubpd  %ymm0, %ymm3                  # d_j
    vsubpd  %ymm0, %ymm5                  # d_k

    vaddpd  %ymm3, %ymm1                  # d_i + d_j
    vaddpd  %ymm5, %ymm1                  # d_i + d_j + d_k

    vmulpd  %ymm15, %ymm1, %ymm1          # 0.125 * sum

    vaddpd  %ymm1, %ymm7                  # c + 0.125*sum

    vmovupd %ymm7, (%r14,%r10,8)          # store to dest

    add     $4, %r10
    jmp     vector_k_loop

scalar_k_loop:
    mov     8(%rsp), %r11                 # load n_minus_1

scalar_k_loop_body:
    cmp     %r11, %r10
    jge     end_k_loop

    # Scalar computation for one element at k = r10
    vmovsd  (%rax,%r10,8), %xmm7          # centre c
    vmovsd  (%rbp,%r10,8), %xmm1          # i+1
    vmovsd  (%rbx,%r10,8), %xmm2          # i-1
    vmovsd  (%rax,%r13,%r10,8), %xmm3     # j+1
    sub     %r13, %rax
    vmovsd  (%rax,%r10,8), %xmm4          # j-1
    add     %r13, %rax
    vmovsd  8(%rax,%r10,8), %xmm5         # k+1
    vmovsd  -8(%rax,%r10,8), %xmm6        # k-1

    vaddsd  %xmm2, %xmm1                  # i+1 + i-1
    vaddsd  %xmm4, %xmm3                  # j+1 + j-1
    vaddsd  %xmm6, %xmm5                  # k+1 + k-1

    vaddsd  %xmm7, %xmm7, %xmm0           # 2*c

    vsubsd  %xmm0, %xmm1                  # d_i
    vsubsd  %xmm0, %xmm3                  # d_j
    vsubsd  %xmm0, %xmm5                  # d_k

    vaddsd  %xmm3, %xmm1                  # d_i + d_j
    vaddsd  %xmm5, %xmm1                  # d_i + d_j + d_k

    vmulsd  %xmm15, %xmm1, %xmm1          # 0.125 * sum

    vaddsd  %xmm1, %xmm7                  # c + 0.125*sum

    vmovsd  %xmm7, (%r14,%r10,8)          # store to dest

    inc     %r10
    jmp     scalar_k_loop_body

end_k_loop:
    # End of k loop, proceed to next j
    inc     %r9
    cmp     %r11, %r9                     # compare j with n_minus_1 (still in r11)
    jl      j_loop

    # End of j loop, proceed to next i
    inc     %r8
    add     %rsi, %r12                    # i_times_n += n
    cmp     %r11, %r8                     # compare i with n_minus_1
    jl      i_loop

    # End of i loop, swap source and dest for next half-step
    xchg    %rdx, %rcx

    dec     %rdi
    jnz     half_step_loop

    # Epilogue
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret

.size heat3d, .-heat3d
