.globl scal
.type scal, @function

# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x

.text
scal:
    # Check if n is large enough for vectorization
    cmp $4, %rdi
    jl .Lscalar_loop       # if n < 4, use scalar loop

    # Set up vector of 4 copies of a
    vbroadcastsd %xmm0, %ymm1   # ymm1 = [a,a,a,a] (4 doubles)

    # Vectorized loop: process 4 elements at a time
    xor %eax, %eax              # i = 0
.Lvector_loop:
    # Check if we have at least 4 elements left
    mov %rdi, %rcx
    sub %rax, %rcx              # remaining = n - i
    cmp $4, %rcx
    jl .Lvector_done            # if remaining < 4, go to scalar

    vmovupd (%rsi,%rax,8), %ymm0    # load 4 doubles
    vmulpd %ymm1, %ymm0, %ymm0      # multiply by a
    vmovupd %ymm0, (%rsi,%rax,8)    # store result

    add $4, %rax                # i += 4
    jmp .Lvector_loop

.Lvector_done:
    # Process remaining elements with scalar loop
    mov %rax, %rcx              # continue from i
    jmp .Lscalar_loop_start

.Lscalar_loop:
    xor %eax, %eax              # i = 0 (start from beginning)

.Lscalar_loop_start:
    cmp %rdi, %rcx              # i < n?
    jge .Ldone

    movsd (%rsi,%rcx,8), %xmm1  # load x[i]
    mulsd %xmm0, %xmm1          # x[i] * a
    movsd %xmm1, (%rsi,%rcx,8)  # store result

    inc %rcx                    # i++
    jmp .Lscalar_loop_start

.Ldone:
    vzeroupper                  # clear upper YMM bits for AVX
    ret

.size scal, .-scal
