    .text
    .globl atax
    .type atax, @function

atax:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = x
    #   r8  = y
    #   r9  = tmp

    # Save callee-saved registers we won't use (none needed per plan)
    # We use only caller-saved registers.

    # r11 = n rounded down to multiple of 4
    mov     %rsi, %r11
    and     $-4, %r11          # r11 = n & ~3

    # Clear y vector part (4 doubles at a time)
    xor     %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    cmpq    %r11, %rax
    jge     .clear_y_scalar
.clear_y_vec:
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    cmpq    %r11, %rax
    jl      .clear_y_vec

.clear_y_scalar:
    cmpq    %rsi, %rax
    jge     .clear_y_done
.clear_y_single:
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    cmpq    %rsi, %rax
    jl      .clear_y_single

.clear_y_done:

    # Outer loop over rows
    mov     %rdi, %rdi         # Already correct
    # rdx = row pointer, r9 = tmp pointer

.row_loop:
    # Dot product: sum A[i][j] * x[j]
    # Vector part: j = 0 to r11 step 4
    xor     %r10, %r10
    vxorpd  %ymm1, %ymm1, %ymm1   # ymm1 = 4 partial sums
    cmpq    %r11, %r10
    jge     .dot_scalar
.dot_vec:
    vmovupd (%rdx,%r10,8), %ymm2      # A[i][j..j+3]
    vmovupd (%rcx,%r10,8), %ymm3      # x[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm2       # A*x
    vaddpd  %ymm2, %ymm1, %ymm1       # accumulate
    add     $4, %r10
    cmpq    %r11, %r10
    jl      .dot_vec

.dot_reduce:
    # Combine 4 lanes into 1 scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1      # add high and low halves
    vpermilpd $1, %xmm1, %xmm2       # swap lanes
    vaddsd  %xmm2, %xmm1, %xmm0      # scalar sum in xmm0

.dot_scalar:
    cmpq    %rsi, %r10
    jge     .dot_done
.dot_single:
    vmovsd  (%rdx,%r10,8), %xmm1     # A[i][j]
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1   # x[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r10
    cmpq    %rsi, %r10
    jl      .dot_single

.dot_done:
    # Store tmp[i]
    vmovsd  %xmm0, (%r9)

    # Update y[j] += A[i][j] * tmp[i]
    # Broadcast tmp[i] to 4 lanes
    vbroadcastsd (%r9), %ymm4

    # Vector part
    xor     %r10, %r10
    cmpq    %r11, %r10
    jge     .update_scalar
.update_vec:
    vmovupd (%rdx,%r10,8), %ymm2      # A[i][j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm2       # A * tmp
    vmovupd (%r8,%r10,8), %ymm3       # y[j..j+3]
    vaddpd  %ymm3, %ymm2, %ymm2       # y + A*tmp
    vmovupd %ymm2, (%r8,%r10,8)       # store y
    add     $4, %r10
    cmpq    %r11, %r10
    jl      .update_vec

.update_scalar:
    cmpq    %rsi, %r10
    jge     .update_done
.update_single:
    vmovsd  (%rdx,%r10,8), %xmm1      # A[i][j]
    vmulsd  %xmm0, %xmm1, %xmm1       # A * tmp
    vaddsd  (%r8,%r10,8), %xmm1, %xmm1 # y + A*tmp
    vmovsd  %xmm1, (%r8,%r10,8)
    inc     %r10
    cmpq    %rsi, %r10
    jl      .update_single

.update_done:
    # Advance row pointer and tmp pointer
    shl     $3, %rsi                 # rsi = n*8
    add     %rsi, %rdx               # advance A row
    shr     $3, %rsi                 # restore n
    add     $8, %r9                  # advance tmp
    dec     %rdi
    jnz     .row_loop

    # Clear upper halves of ymm registers
    vzeroupper
    ret

    .size atax, .-atax
