.text
.globl prefix_sum
.type  prefix_sum, @function
.size  prefix_sum, .-prefix_sum

prefix_sum:
    ; Input (System V ABI):
    ;   %rdi = n
    ;   %rsi = a   (const long *)
    ;   %rdx = out (long *)
    ;
    ; Register plan (all caller-saved, no saves needed):
    ;   %rax  = running sum (scalar)
    ;   %rcx  = element index
    ;   %r8   = n & ~3  (vectorized portion length)
    ;   %r9   = temp / remaining count
    ;   %r10  = temp (scalar loop)
    ;   %ymm3 = [64, 0, 0, 0]  shift-amounts for right-shift by 1
    ;   %ymm4 = [64, 64, 0, 0] shift-amounts for right-shift by 2
    ;   %ymm0 = data
    ;   %ymm1 = temp
    ;
    ; Algorithm (block of 4 with AVX2):
    ;   local_prefix = [a, a+b, a+b+c, a+b+c+d]  via 2 tree-level adds
    ;   result       = local_prefix + broadcast(running_sum)
    ;   running_sum += a+b+c+d  (extract element 3)

    ; --- setup shift-constant registers (do once) ---
    vmovq    $64, %xmm3               ; ymm3 = [64, 0, 0, 0]
    vpermq   $0x50, %ymm3, %ymm4     ; ymm4 = [64, 64, 0, 0]

    ; --- initialize ---
    xorq     %rax, %rax              ; running_sum = 0
    xorq     %rcx, %rcx              ; index = 0
    movq     %rdi, %r8
    andq     $-4, %r8                ; r8 = largest multiple of 4 <= n

    ; --- main vectorized loop (4 elements per iteration) ---
1:
    vmovdqu  16(%rsi, %rcx, 8), %ymm0   ; load a[i .. i+3]
    vpsrlvq  %ymm3, %ymm0, %ymm1        ; shift right 1: [0, a, b, c]
    vpaddq   %ymm1, %ymm0, %ymm0        ; [a, a+b, b+c, c+d]
    vpsrlvq  %ymm4, %ymm0, %ymm1        ; shift right 2: [0, 0, a, a+b]
    vpaddq   %ymm1, %ymm0, %ymm0        ; local prefix: [a, a+b, a+b+c, a+b+c+d]

    ; extract element 3 (the block sum) and update running sum
    vpermpd  $0x03, %ymm0, %ymm1        ; ymm1[0] = ymm0[3]
    movq     %ymm1, %r9                 ; r9 = a+b+c+d
    addq     %r9, %rax                  ; running_sum += block_sum

    ; add running sum to all 4 elements and store
    vpbroadcastq %rax, %ymm1            ; [rs, rs, rs, rs]
    vpaddq     %ymm1, %ymm0, %ymm0     ; final result
    vmovdqu    %ymm0, (%rdx, %rcx, 8)  ; store 4 elements

    addq       $4, %rcx
    cmpq       %r8, %rcx
    jne        1b

    ; --- scalar remainder (0 to 3 elements) ---
    movq       %rdi, %r9
    subq       %rcx, %r9                ; r9 = n - rcx
    testq      %r9, %r9
    jz         3f

2:
    movq       (%rsi, %rcx, 8), %r10
    addq       %r10, %rax
    movq       %rax, (%rdx, %rcx, 8)
    incq       %rcx
    decq       %r9
    jne        2b

3:
    ret
