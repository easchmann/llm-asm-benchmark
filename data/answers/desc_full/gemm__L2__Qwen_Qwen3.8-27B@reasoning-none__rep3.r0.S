# gemm: C = alpha * A * B + beta * C
# A is ni x nk, B is nk x nj, C is ni x nj, all row-major
# x86-64 System V:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = alpha (in xmm0)
#   r8  = beta  (in xmm1)
#   r9  = C
#   [rsp+8]  = A
#   [rsp+16] = B

    .text
    .globl gemm
    .p2align 4

# We'll implement a simple triple-loop GEMM:
# for i in 0..ni:
#   for j in 0..nj:
#     sum = 0
#     for k in 0..nk:
#       sum += A[i,k] * B[k,j]
#     C[i,j] = alpha * sum + beta * C[i,j]
#
# This is O(ni*nj*nk) with no blocking, but correct.
# We'll use scalar SSE2/AVX for simplicity and correctness.
# Actually, let's use a slightly more efficient approach:
# Loop over i, then j, then k.
# Load A[i,k] and B[k,j], multiply, accumulate.
# 
# Registers:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   r9 = C
#   r10 = A (from stack)
#   r11 = B (from stack)
#
# Loop variables:
#   r12 = i
#   r13 = j
#   r14 = k
#
# We'll save/restore as needed.

gemm:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov rbp, rsp
    
    # Save incoming pointers
    mov r10, [rsp+8]      # A  (7 pushes before, so offset is 7*8+8 = 64? Let's be careful)
    # Actually: after 7 pushes, rsp points to saved r15.
    # Original stack:
    #   [rsp+0]  = r15 (just pushed)
    #   [rsp+8]  = r14
    #   [rsp+16] = r13
    #   [rsp+24] = r12
    #   [rsp+32] = rbx
    #   [rsp+40] = rbp
    #   [rsp+48] = return address
    #   [rsp+56] = A
    #   [rsp+64] = B
    # Wait, the original arguments were:
    #   rdi, rsi, rdx, rcx(xmm0), r8(xmm1), r9, [orig_rsp+8]=A, [orig_rsp+16]=B
    # After pushing 7 registers, orig_rsp = rsp + 7*8 = rsp + 56
    # So A is at [rsp+56], B is at [rsp+64]
    
    mov r10, [rsp+56]     # A
    mov r11, [rsp+64]     # B
    
    # rdi = ni, rsi = nj, rdx = nk
    # r9 = C
    # xmm0 = alpha, xmm1 = beta
    
    # If ni, nj, nk are all 0, return (but problem says at least 1)
    # Still, guard against it.
    cmp rdi, 1
    jb .done
    cmp rsi, 1
    jb .done
    cmp rdx, 1
    jb .done
    
    xor r12, r12          # i = 0
    
.Li_loop:
    cmp r12, rdi
    jge .done
    
    # Compute base pointer for row i of C and A
    # A row i: A + i * nk * 8
    # C row i: C + i * nj * 8
    mov rax, r12
    imul rax, rdx          # i * nk
    shl rax, 3             # * 8 for bytes
    lea rbx, [r10+rax]     # ptr_A_i = A + i*nk*8
    
    mov rax, r12
    imul rax, rsi          # i * nj
    shl rax, 3             # * 8
    lea r15, [r9+rax]      # ptr_C_i = C + i*nj*8
    
    xor r13, r13          # j = 0
    
.Lj_loop:
    cmp r13, rsi
    jge .Lnext_i
    
    # Compute B column j offset: B + k*nj + j for each k
    # We'll loop k from 0 to nk-1
    # Accumulator for sum
    xorpd xmm2
    
    xor r14, r14          # k = 0
    
.Lk_loop:
    cmp r14, rdx
    jge .Lk_done
    
    # Load A[i,k]: ptr_A_i + k*8
    mov rax, r14
    shl rax, 3
    movsd xmm3, [rbx+rax]
    
    # Load B[k,j]: B + k*nj + j
    # B[k,j] = B[k*nj + j]
    mov rax, r14
    imul rax, rsi          # k * nj
    mov rcx, r13
    add rcx, rax           # k*nj + j
    shl rcx, 3             # * 8
    movsd xmm4, [r11+rcx]
    
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r14
    jmp .Lk_loop
    
.Lk_done:
    # xmm2 = sum
    # C[i,j] = alpha * sum + beta * C[i,j]
    # Load C[i,j]
    mov rax, r13
    shl rax, 3
    movsd xmm5, [r15+rax]
    
    mulsd xmm2, xmm0       # alpha * sum
    mulsd xmm5, xmm1       # beta * C[i,j]
    addsd xmm2, xmm5       # alpha*sum + beta*C[i,j]
    
    movsd [r15+rax], xmm2
    
    inc r13
    jmp .Lj_loop
    
.Lnext_i:
    inc r12
    jmp .Li_loop
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

    .size gemm, .-gemm
