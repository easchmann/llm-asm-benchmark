.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Prologue: save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Argument registers (System V AMD64 ABI):
    #   RDI = n
    #   XMM0 = alpha
    #   XMM1 = beta
    #   RSI = A
    #   RDX = B
    #   RCX = tmp
    #   R8  = x
    #   R9  = y

    # Save arguments into dedicated registers
    mov     %rdi, %rbx        # %rbx = original_n (callee-saved)
    mov     %rdx, %r12        # %r12 = B_row (callee-saved)
    mov     %rcx, %r13        # %r13 = tmp_ptr (callee-saved)
    mov     %r9,  %r14        # %r14 = y_ptr   (callee-saved)
    mov     %rsi, %r11        # %r11 = A_row   (caller-saved)
    mov     %rdi, %r10        # %r10 = stride = n * 8
    shl     $3, %r10
    mov     %rdi, %r9         # %r9  = outer loop counter (caller-saved)

    # Compute n_vec = n / 4 (number of vector iterations)
    mov     %rdi, %rax
    xor     %rdx, %rdx
    mov     $4, %rcx
    div     %rcx
    mov     %rax, %r15        # %r15 = n_vec (callee-saved)

    # Broadcast alpha and beta to XMM5, XMM6 (caller-saved, no need to preserve)
    vmovapd %xmm0, %xmm5      # alpha
    vmovapd %xmm1, %xmm6      # beta

# Main outer loop over rows i = 0 .. n-1
outer_loop:
    test    %r9, %r9
    jz      done

    # Zero vector accumulators for tmp_i and y_i
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    # Set up pointers for the current row
    mov     %r11, %rsi        # %rsi = pA = A_row
    mov     %r12, %rdi        # %rdi = pB = B_row
    mov     %r15, %rcx        # %rcx = inner loop counter (n_vec)
    xor     %rax, %rax        # %rax = byte offset = 0

    test    %rcx, %rcx
    jz      vec_loop_done

# Vectorized inner loop (process 4 doubles per iteration)
vec_loop:
    vmovupd (%rsi,%rax), %ymm2        # load 4 doubles from A
    vmovupd (%rdi,%rax), %ymm3        # load 4 doubles from B
    vmovupd (%r8,%rax),  %ymm4        # load 4 doubles from x
    vmulpd  %ymm4, %ymm2, %ymm2       # A * x
    vmulpd  %ymm4, %ymm3, %ymm3       # B * x
    vaddpd  %ymm2, %ymm0, %ymm0       # accumulate tmp_i
    vaddpd  %ymm3, %ymm1, %ymm1       # accumulate y_i
    add     $32, %rax                 # advance by 4*8 bytes
    dec     %rcx
    jnz     vec_loop

vec_loop_done:
    # Horizontal sum of ymm0 (tmp_i partial) -> xmm0
    vextractf128 $1, %ymm0, %xmm7
    vaddpd       %xmm7, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0   # xmm0[0] = sum of 4 lanes

    # Horizontal sum of ymm1 (y_i partial) -> xmm1
    vextractf128 $1, %ymm1, %xmm7
    vaddpd       %xmm7, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1   # xmm1[0] = sum of 4 lanes

    # Remainder loop (n % 4 elements)
    mov     %rbx, %rdx
    and     $3, %rdx                  # %rdx = rem = n & 3
    test    %rdx, %rdx
    jz      rem_done

rem_loop:
    vmovsd  (%rsi,%rax), %xmm2        # load A element
    vmovsd  (%rdi,%rax), %xmm3        # load B element
    vmovsd  (%r8,%rax),  %xmm4        # load x element
    vmulsd  %xmm4, %xmm2, %xmm2       # A * x
    vmulsd  %xmm4, %xmm3, %xmm3       # B * x
    vaddsd  %xmm2, %xmm0, %xmm0       # accumulate tmp_i
    vaddsd  %xmm3, %xmm1, %xmm1       # accumulate y_i
    add     $8, %rax
    dec     %rdx
    jnz     rem_loop

rem_done:
    # Store tmp[i]
    vmovsd  %xmm0, (%r13)

    # y[i] = alpha * tmp_i + beta * y_i
    vmulsd  %xmm5, %xmm0, %xmm2       # alpha * tmp_i
    vmulsd  %xmm6, %xmm1, %xmm3       # beta * y_i
    vaddsd  %xmm2, %xmm3, %xmm1       # y_i
    vmovsd  %xmm1, (%r14)             # store y[i]

    # Advance to next row
    add     %r10, %r11                # A_row += stride
    add     %r10, %r12                # B_row += stride
    add     $8, %r13                  # tmp_ptr += 8
    add     $8, %r14                  # y_ptr += 8
    dec     %r9                       # decrement outer counter
    jnz     outer_loop

done:
    # Epilogue: restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size gesummv, .-gesummv
