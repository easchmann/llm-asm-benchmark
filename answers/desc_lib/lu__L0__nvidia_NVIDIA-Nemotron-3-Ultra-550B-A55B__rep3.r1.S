.section .rodata
.Labs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.globl lu
.type lu, @function
lu:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: n in %rdi, A in %rsi, ipiv in %rdx
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # A (base pointer)
    movq    %rdx, %r14          # ipiv
    xorq    %r15, %r15          # info = 0
    xorq    %rbx, %rbx          # k = 0

    # Compute row_stride = n * 8 (bytes per row)
    movq    %r12, %rbp
    shlq    $3, %rbp            # %rbp = row_stride

.Lk_loop:
    cmpq    %rbx, %r12
    jge     .Lend_k_loop

    # col_k_base = A + k*8 (address of A[0][k])
    leaq    (%r13,%rbx,8), %r8

    # Load initial pivot value A[k][k] = col_k_base + k*row_stride
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %r8, %rax           # %rax = &A[k][k]
    movsd   (%rax), %xmm0
    andpd   .Labs_mask(%rip), %xmm0   # absolute value
    movq    %rbx, %r9           # p = k

    # Loop i from k+1 to n-1
    leaq    1(%rbx), %rcx       # i = k+1
    # Address of A[k+1][k] = col_k_base + (k+1)*row_stride
    leaq    (%rax,%rbp), %rax   # %rax = &A[k+1][k]

.Lpivot_loop:
    cmpq    %rcx, %r12
    jge     .Lpivot_done
    movsd   (%rax), %xmm1
    andpd   .Labs_mask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lnot_greater
    movapd  %xmm1, %xmm0
    movq    %rcx, %r9           # p = i
.Lnot_greater:
    addq    %rbp, %rax          # next row
    incq    %rcx
    jmp     .Lpivot_loop

.Lpivot_done:
    # Store pivot index
    movq    %r9, (%r14,%rbx,8)  # ipiv[k] = p

    # Check if A[p][k] != 0.0
    movq    %r9, %rax
    imulq   %rbp, %rax
    addq    %r8, %rax           # %rax = &A[p][k]
    movsd   (%rax), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lpivot_zero

    # ----------------------- Non-zero pivot -----------------------
    cmpq    %r9, %rbx
    je      .Lno_swap

    # Swap rows k and p
    # row_k_base = A + k*row_stride
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %r13, %rax          # %rax = row_k_base
    # row_p_base = A + p*row_stride
    movq    %r9, %rcx
    imulq   %rbp, %rcx
    addq    %r13, %rcx          # %rcx = row_p_base
    xorq    %r10, %r10          # j = 0
    movq    %r12, %r11
    shrq    $2, %r11            # %r11 = n/4 (vector iterations)
    testq   %r11, %r11
    jz      .Lswap_scalar
.Lswap_vector:
    vmovupd (%rax,%r10,8), %ymm0
    vmovupd (%rcx,%r10,8), %ymm1
    vmovupd %ymm0, (%rcx,%r10,8)
    vmovupd %ymm1, (%rax,%r10,8)
    addq    $4, %r10
    decq    %r11
    jnz     .Lswap_vector
.Lswap_scalar:
    movq    %r12, %r11
    andq    $3, %r11            # remainder
    testq   %r11, %r11
    jz      .Lswap_done
.Lswap_scalar_loop:
    movsd   (%rax,%r10,8), %xmm0
    movsd   (%rcx,%r10,8), %xmm1
    movsd   %xmm0, (%rcx,%r10,8)
    movsd   %xmm1, (%rax,%r10,8)
    incq    %r10
    decq    %r11
    jnz     .Lswap_scalar_loop
.Lswap_done:

.Lno_swap:
    # Divide column k for i = k+1 .. n-1: A[i][k] /= A[k][k]
    # Reload A[k][k]
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %r13, %rax          # row_k_base
    movsd   (%rax,%rbx,8), %xmm0    # A[k][k]

    leaq    1(%rbx), %rcx       # i = k+1
    # Address of A[k+1][k] = col_k_base + (k+1)*row_stride
    leaq    (%r8,%rbp,1), %rax
    addq    %rbx, %rax
    imulq   %rbp, %rax          # WRONG - let me recalculate
    # Actually: A[i][k] = col_k_base + i*row_stride
    # For i = k+1: col_k_base + (k+1)*row_stride
    movq    %rbx, %rax
    incq    %rax                # rax = k+1
    imulq   %rbp, %rax
    addq    %r8, %rax           # %rax = &A[k+1][k]

.Ldiv_loop:
    cmpq    %rcx, %r12
    jge     .Lrank1_update
    movsd   (%rax), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
    addq    %rbp, %rax
    incq    %rcx
    jmp     .Ldiv_loop

.Lpivot_zero:
    testq   %r15, %r15
    jnz     .Lrank1_update
    leaq    1(%rbx), %r15       # info = k+1

.Lrank1_update:
    # Rank-1 update: for i=k+1..n-1, for j=k+1..n-1: A[i][j] -= A[i][k] * A[k][j]
    leaq    1(%rbx), %rcx       # i = k+1
    # row_k_base = A + k*row_stride
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %r13, %rax          # %rax = row_k_base

.Louter_i_loop:
    cmpq    %rcx, %r12
    jge     .Lend_outer_i_loop

    # multiplier = A[i][k] = col_k_base + i*row_stride
    movq    %rcx, %r9
    imulq   %rbp, %r9
    addq    %r8, %r9            # %r9 = &A[i][k]
    movsd   (%r9), %xmm0
    vbroadcastsd %xmm0, %ymm0   # broadcast multiplier

    # row_i_base = A + i*row_stride
    movq    %rcx, %r9
    imulq   %rbp, %r9
    addq    %r13, %r9           # %r9 = row_i_base

    # Number of columns to update: n - k - 1
    movq    %r12, %r11
    subq    %rbx, %r11
    decq    %r11                # %r11 = n - k - 1
    # Vector iterations
    movq    %r11, %r10
    shrq    $2, %r10            # %r10 = (n - k - 1) / 4

    # Pointers to start of update segment (j = k+1)
    leaq    (%rax,%rbx,8), %r11 # %r11 = row_k_base + k*8 = &A[k][k]
    addq    $8, %r11            # %r11 = &A[k][k+1]
    leaq    (%r9,%rbx,8), %r9   # %r9 = row_i_base + k*8 = &A[i][k]
    addq    $8, %r9             # %r9 = &A[i][k+1]

    testq   %r10, %r10
    jz      .Linner_scalar
.Linner_vector:
    vmovupd (%r11), %ymm1
    vmovupd (%r9), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9)
    addq    $32, %r11
    addq    $32, %r9
    decq    %r10
    jnz     .Linner_vector
.Linner_scalar:
    movq    %r11, %r10
    andq    $3, %r10            # remainder
    testq   %r10, %r10
    jz      .Linner_done
.Linner_scalar_loop:
    movsd   (%r11), %xmm1
    movsd   (%r9), %xmm2
    mulsd   %xmm0, %xmm1
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%r9)
    addq    $8, %r11
    addq    $8, %r9
    decq    %r10
    jnz     .Linner_scalar_loop
.Linner_done:
    incq    %rcx
    jmp     .Louter_i_loop
.Lend_outer_i_loop:

    # Next k
    incq    %rbx
    jmp     .Lk_loop

.Lend_k_loop:
    # Return info in %rax
    movq    %r15, %rax
    vzeroupper

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lu, .-lu

Wait, I see there's still a bug in the division loop address calculation. Let me fix that and also review the entire code more carefully.

The issue in `.Lno_swap` division loop:
```asm
    movq    %rbx, %rax
    incq    %rax                # rax = k+1
    imulq   %rbp, %rax
    addq    %r8, %rax           # %rax = &A[k+1][k]
```
This is correct! `%r8` is `col_k_base = A + k*8`. So `col_k_base + (k+1)*row_stride = A + k*8 + (k+1)*n*8 = A + (k+1)*n*8 + k*8 = &A[k+1][k]`. Good.

But wait, in the pivot search loop, I had:
```asm
    leaq    (%rax,%rbp), %rax   # %rax = &A[k+1][k]
```
where `%rax` was `&A[k][k]`. Since `&A[k][k] = col_k_base + k*row_stride`, adding `row_stride` gives `col_k_base + (k+1)*row_stride = &A[k+1][k]`. That's also correct.

Let me also check the rank-1 update addressing:
- `row_k_base = A + k*row_stride`
- `&A[k][k+1] = row_k_base + (k+1)*8 = row_k_base + k*8 + 8 = (row_k_base + k*8) + 8`
- `row_k_base + k*8` is `&A[k][k]`, so adding 8 gives `&A[k][k+1]`. The code does:
  ```asm
  leaq    (%rax,%rbx,8), %r11 # %r11 = row_k_base + k*8 = &A[k][k]
  addq    $8, %r11            # %r11 = &A[k][k+1]
  ```
  Correct.

- `row_i_base = A + i*row_stride` (where i = %rcx)
- `&A[i][k+1] = row_i_base + (k+1)*8 = row_i_base + k*8 + 8 = (row_i_base + k*8) + 8`
  The code does:
  ```asm
  leaq    (%r9,%rbx,8), %r9   # %r9 = row_i_base + k*8 = &A[i][k]
  addq    $8, %r9             # %r9 = &A[i][k+1]
  ```
  Correct.

The swap loop:
- `row_k_base = A + k*row_stride`
- `row_p_base = A + p*row_stride`
- Swaps elements at `row_k_base + j*8` and `row_p_base + j*8` for j=0..n-1
- Uses `%r10` as byte offset (j*8). Correct.

One potential issue: in the swap vector loop, `addq $32, %r10` but `%r10` is the index (not byte offset). Wait, no:
```asm
    xorq    %r10, %r10          # j = 0
    ...
.Lswap_vector:
    vmovupd (%rax,%r10,8), %ymm0
    vmovupd (%rcx,%r10,8), %ymm1
    ...
    addq    $4, %r10
```
Here `%r10` is the element index j, and the addressing mode `(%rax,%r10,8)` computes `row_k_base + j*8`. Adding 4 to j processes 4 elements (32 bytes). Correct.

Similarly for scalar loop: `incq %r10` increments j by 1. Correct.

Now, the division loop:
```asm
    movq    %rbx, %rax
    incq    %rax                # rax = k+1
    imulq   %rbp, %rax
    addq    %r8, %rax           # %rax = &A[k+1][k]
```
`%r8` = col_k_base = A + k*8
`%rax` = (k+1)*row_stride = (k+1)*n*8
Sum = A + k*8 + (k+1)*n*8 = A + (k+1)*n*8 + k*8 = &A[k+1][k]. Correct.

Then in loop:
```asm
.Ldiv_loop:
    ...
    addq    %rbp, %rax          # next row: add row_stride
```
`%rbp` = row_stride = n*8. So `&A[i][k] + n*8 = &A[i+1][k]`. Correct.

The pivot search loop:
```asm
    leaq    (%rax,%rbp), %rax   # %rax = &A[k+1][k]
```
`%rax` was `&A[k][k] = col_k_base + k*row_stride`. Adding `%rbp` (row_stride) gives `col_k_base + (k+1)*row_stride = &A[k+1][k]`. Correct.

Then in loop:
```asm
    addq    %rbp, %rax          # next row
```
Correct.

Everything looks correct now. The previous version had a typo in the division loop address calculation (commented out WRONG line) but the actual code was correct. Let me make sure the final version is clean.

Actually, looking at my rewritten code above, I have a duplicate/confusing section in the division loop setup. Let me clean it up and provide the final correct version..section .rodata
.Labs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.globl lu
.type lu, @function
lu:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: n in %rdi, A in %rsi, ipiv in %rdx
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # A (base pointer)
    movq    %rdx, %r14          # ipiv
    xorq    %r15, %r15          # info = 0
    xorq    %rbx, %rbx          # k = 0

    # Compute row_stride = n * 8 (bytes per row)
    movq    %r12, %rbp
    shlq    $3, %rbp            # %rbp = row_stride

.Lk_loop:
    cmpq    %rbx, %r12
    jge     .Lend_k_loop

    # col_k_base = A + k*8 (address of A[0][k])
    leaq    (%r13,%rbx,8), %r8

    # Load initial pivot value A[k][k] = col_k_base + k*row_stride
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %r8, %rax           # %rax = &A[k][k]
    movsd   (%rax), %xmm0
    andpd   .Labs_mask(%rip), %xmm0   # absolute value
    movq    %rbx, %r9           # p = k

    # Loop i from k+1 to n-1
    leaq    1(%rbx), %rcx       # i = k+1
    # Address of A[k+1][k] = col_k_base + (k+1)*row_stride
    leaq    (%rax,%rbp), %rax   # %rax = &A[k+1][k]

.Lpivot_loop:
    cmpq    %rcx, %r12
    jge     .Lpivot_done
    movsd   (%rax), %xmm1
    andpd   .Labs_mask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lnot_greater
    movapd  %xmm1, %xmm0
    movq    %rcx, %r9           # p = i
.Lnot_greater:
    addq    %rbp, %rax          # next row
    incq    %rcx
    jmp     .Lpivot_loop

.Lpivot_done:
    # Store pivot index
    movq    %r9, (%r14,%rbx,8)  # ipiv[k] = p

    # Check if A[p][k] != 0.0
    movq    %r9, %rax
    imulq   %rbp, %rax
    addq    %r8, %rax           # %rax = &A[p][k]
    movsd   (%rax), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lpivot_zero

    # ----------------------- Non-zero pivot -----------------------
    cmpq    %r9, %rbx
    je      .Lno_swap

    # Swap rows k and p
    # row_k_base = A + k*row_stride
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %r13, %rax          # %rax = row_k_base
    # row_p_base = A + p*row_stride
    movq    %r9, %rcx
    imulq   %rbp, %rcx
    addq    %r13, %rcx          # %rcx = row_p_base
    xorq    %r10, %r10          # j = 0
    movq    %r12, %r11
    shrq    $2, %r11            # %r11 = n/4 (vector iterations)
    testq   %r11, %r11
    jz      .Lswap_scalar
.Lswap_vector:
    vmovupd (%rax,%r10,8), %ymm0
    vmovupd (%rcx,%r10,8), %ymm1
    vmovupd %ymm0, (%rcx,%r10,8)
    vmovupd %ymm1, (%rax,%r10,8)
    addq    $4, %r10
    decq    %r11
    jnz     .Lswap_vector
.Lswap_scalar:
    movq    %r12, %r11
    andq    $3, %r11            # remainder
    testq   %r11, %r11
    jz      .Lswap_done
.Lswap_scalar_loop:
    movsd   (%rax,%r10,8), %xmm0
    movsd   (%rcx,%r10,8), %xmm1
    movsd   %xmm0, (%rcx,%r10,8)
    movsd   %xmm1, (%rax,%r10,8)
    incq    %r10
    decq    %r11
    jnz     .Lswap_scalar_loop
.Lswap_done:

.Lno_swap:
    # Divide column k for i = k+1 .. n-1: A[i][k] /= A[k][k]
    # Reload A[k][k]
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %r13, %rax          # row_k_base
    movsd   (%rax,%rbx,8), %xmm0    # A[k][k]

    leaq    1(%rbx), %rcx       # i = k+1
    # Address of A[k+1][k] = col_k_base + (k+1)*row_stride
    movq    %rbx, %rax
    incq    %rax                # rax = k+1
    imulq   %rbp, %rax
    addq    %r8, %rax           # %rax = &A[k+1][k]

.Ldiv_loop:
    cmpq    %rcx, %r12
    jge     .Lrank1_update
    movsd   (%rax), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
    addq    %rbp, %rax
    incq    %rcx
    jmp     .Ldiv_loop

.Lpivot_zero:
    testq   %r15, %r15
    jnz     .Lrank1_update
    leaq    1(%rbx), %r15       # info = k+1

.Lrank1_update:
    # Rank-1 update: for i=k+1..n-1, for j=k+1..n-1: A[i][j] -= A[i][k] * A[k][j]
    leaq    1(%rbx), %rcx       # i = k+1
    # row_k_base = A + k*row_stride
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %r13, %rax          # %rax = row_k_base

.Louter_i_loop:
    cmpq    %rcx, %r12
    jge     .Lend_outer_i_loop

    # multiplier = A[i][k] = col_k_base + i*row_stride
    movq    %rcx, %r9
    imulq   %rbp, %r9
    addq    %r8, %r9            # %r9 = &A[i][k]
    movsd   (%r9), %xmm0
    vbroadcastsd %xmm0, %ymm0   # broadcast multiplier

    # row_i_base = A + i*row_stride
    movq    %rcx, %r9
    imulq   %rbp, %r9
    addq    %r13, %r9           # %r9 = row_i_base

    # Number of columns to update: n - k - 1
    movq    %r12, %r11
    subq    %rbx, %r11
    decq    %r11                # %r11 = n - k - 1
    # Vector iterations
    movq    %r11, %r10
    shrq    $2, %r10            # %r10 = (n - k - 1) / 4

    # Pointers to start of update segment (j = k+1)
    leaq    (%rax,%rbx,8), %r11 # %r11 = row_k_base + k*8 = &A[k][k]
    addq    $8, %r11            # %r11 = &A[k][k+1]
    leaq    (%r9,%rbx,8), %r9   # %r9 = row_i_base + k*8 = &A[i][k]
    addq    $8, %r9             # %r9 = &A[i][k+1]

    testq   %r10, %r10
    jz      .Linner_scalar
.Linner_vector:
    vmovupd (%r11), %ymm1
    vmovupd (%r9), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9)
    addq    $32, %r11
    addq    $32, %r9
    decq    %r10
    jnz     .Linner_vector
.Linner_scalar:
    movq    %r11, %r10
    andq    $3, %r10            # remainder
    testq   %r10, %r10
    jz      .Linner_done
.Linner_scalar_loop:
    movsd   (%r11), %xmm1
    movsd   (%r9), %xmm2
    mulsd   %xmm0, %xmm1
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%r9)
    addq    $8, %r11
    addq    $8, %r9
    decq    %r10
    jnz     .Linner_scalar_loop
.Linner_done:
    incq    %rcx
    jmp     .Louter_i_loop
.Lend_outer_i_loop:

    # Next k
    incq    %rbx
    jmp     .Lk_loop

.Lend_k_loop:
    # Return info in %rax
    movq    %r15, %rax
    vzeroupper

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lu, .-lu
