    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # Use only caller-saved registers: rax, rcx, rdx, rsi, rdi, r8-r11
    xor    %r8, %r8                  # i = 0
    # row stride in bytes = 8*n
    lea    (%rdi,%rdi,8), %r9        # r9 = 9*n (unused, but we'll compute later)
    # we'll keep rdi = n unchanged throughout

.row_loop:
    cmp    %rdi, %r8
    jge    .done                     # if i >= n, done

    # r10 = i+1  (number of elements to process in this row)
    lea    1(%r8), %r10
    # r11 = (i+1) & -4  (number of elements processed by vectors)
    mov    %r10, %r11
    and    $-4, %r11

    # reset accumulators
    vxorpd %ymm0, %ymm0, %ymm0

    # row pointer = L + i*n*8  (but we'll use rsi as row pointer and advance after row)
    # For this row, use rax as the row pointer
    mov    %rsi, %rax

    # vector part: j from 0 to r11-1, step 4
    xor    %r9, %r9                  # j = 0
    test   %r11, %r11
    jz     .after_vector

.vector_loop:
    cmpq   %r11, %r9
    jge    .after_vector
    vmovupd (%rax,%r9,8), %ymm1      # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1   # * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    add    $4, %r9
    jmp    .vector_loop

.after_vector:
    # horizontal reduction of ymm0 (four doubles) to scalar in xmm0 (low)
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vpermilpd $1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0      # now low 64 bits contain sum

    # store partial sum to y[i] (will be updated by scalar tail)
    vmovsd  %xmm0, (%rcx,%r8,8)

    # scalar tail: for j = r9 (current j) to i
.scalar_loop:
    cmpq   %r10, %r9
    jge    .row_done
    movsd  (%rax,%r9,8), %xmm1
    mulsd  (%rdx,%r9,8), %xmm1
    addsd  (%rcx,%r8,8), %xmm1
    movsd  %xmm1, (%rcx,%r8,8)
    inc    %r9
    jmp    .scalar_loop

.row_done:
    # advance row pointer by 8*n bytes
    lea    (%rsi,%rdi,8), %rsi
    inc    %r8
    jmp    .row_loop

.done:
    vzeroupper
    ret

    .size trmv, .-trmv
