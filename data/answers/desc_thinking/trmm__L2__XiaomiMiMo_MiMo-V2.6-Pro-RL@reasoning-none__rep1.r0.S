# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B = alpha * A^T * B, where A is an m x m unit lower triangular
# matrix (assumed to have 1s on its diagonal, hence A^T is unit upper
# triangular) and B is an m x n matrix.
#
# Register usage:
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rcx = pointer to A (later B row main iterator)
#   r8  = pointer to B (later row pointers / inner loop index)
#
# The computation is performed overwriting the rows of B.
# Since A^T is unit upper triangular:
#   (A^T B)[i, j] = alpha * B[i, j] + sum_{k=i+1}^{m-1} alpha * A[k, i] * B[k, j]
#
# We first multiply row 0 of B by alpha.
# Then for i from 0 to m-2, row i accumulates alpha * A[k, i] * row k for
# k from i+1 to m-1.
# Note that we must perform accumulation into row i BEFORE it is updated
# (in its own iteration step), or rather, since row i was already updated
# by its previous step's alpha multiplication... wait. Actually row i is
# updated in step i (scaled by alpha) BEFORE it participates in updating
# row 0..i-1. So the order of operations is fine: we use B[m-1..i+1] BEFORE
# they are modified? No! Rows are updated starting from row 0 going down.
# A[k, i] * B[k] requires B[k] for k > i. B[k] is currently unmodified
# for k > i because we have only modified rows 0..i so far.
# Yes, the standard algorithm: scale row 0, then for each i in 0..m-2:
# use unmodified rows i+1..m-1 to update row i (starting from row i which
# is already scaled), and then finish. Actually we must be careful:
#   Row i is updated at step i with B[i] = alpha * B[i] originally.
#   But before step i, row i was untouched? No, row i was used to update
#   row 0..i-1, but not modified.
#   Wait, if we modify row 0 first, then row 0 modification must happen
#   BEFORE using row 0.
#
# Let me restart the algorithm cleanly:
# for i = 0 to m-1:
#   B[i,:] *= alpha   (scale row i)
#   for k = i+1 to m-1:
#     B[i,:] += (alpha * A[k, i]) * B[k,:]
#
# But this is wrong because B[k,:] needs to be scaled by alpha too, and
# if we scale rows in order 0..m-1, then when processing i, rows k > i
# are not yet scaled. Instead, since alpha factors out:
#   (A^T B) = alpha * ((A^T) B)
# We accumulate in a way that alpha is applied as a prefix. Let's just write:
# Btmp = A^T * B (unmodified B)
# Then B = alpha * Btmp.
#
# To avoid allocating extra memory, we write the result back to rows of B
# in order 0 to m-1. Since A^T is unit upper triangular, row i of the result
# depends only on rows i..m-1 of the input B. So processes rows in order
# 0, 1, 2, ... works: write row i of result before reading rows > i.
#
#   result[i,:] = B[i,:] + sum_{k=i+1}^{m-1} A[k,i] * B[k,:]
#
# And finally, we scale each result row by alpha. Actually, we can just
# scale result[i,:] by alpha at the end.
#
# So the algorithm:
# for i = 0 to m-1:
#   dest_row = B[i, :]
#   result_i = (1.0) * B[i,:]  (copy)
#   for k = i+1 to m-1:
#     result_i += A[k, i] * B[k,:]
#   scale result_i by alpha
#   write result_i to B[i,:]
#
# But this needs scratch space. Instead:
#   Initialize a vector accumulator (or process column by column) per row,
#   then write directly. Since we're processing rows top-to-bottom, and we
#   read rows k > i which are unmodified (as long as we don't write them yet).
#   After we write row i, we won't need it again (because rows < i don't
#   use row i after we've written them... wait, yes they do, but we've already
#   written rows 0..i-1 BEFORE row i. So no issue).
#
# Wait: row 0 uses rows 0..m-1. Row 1 uses rows 1..m-1. So processing in
# order 0, 1, 2, ..., m-1:
#   When processing row i, rows 0..i-1 are already written (with final values),
#   rows i..m-1 hold original B values (unmodified).
#   Actually row i itself is being written; we need its original B value too,
#   but we read it and write over it in the same iteration. That's fine.
#
# So:
# for i = 0 to m-1:
#   (new B[i,:]) = (alpha) * ( B[i,:] + sum_{k=i+1}^{m-1} A[k,i] * B[k,:] )
#   write to B[i,:]
#
# Implementation:
# For each row i, accumulate across rows k=i+1..m-1 scalar-by-scalar or
# vector across columns of B.
#
# Accumulation across columns of B for a fixed (i, k) pair:
#   B[i, j] += A[k, i] * B[k, j], for j = 0..n-1
#
# We'll vectorize across columns of B (n is arbitrary but is the long loop).
#
# The inner column loop processes 4 doubles per iteration with AVX2.
#
# Pseudocode for the row loop:
#  for i in 0..m-1:
#     B_row_i = &B[i*n]
#     B_row_i[0..n-1] *= alpha     (do at end or after accumulation; do at end)
#     for k from i+1 to m-1:
#        a_ki = alpha * A[k*m + i]  (apply alpha here)
#        B_row_k = &B[k*n]
#        for j in 0..n-1 vectorized:
#           B_row_i[j] += a_ki * B_row_k[j]
#     Then apply alpha to B_row_i? No wait, I already applied alpha to a_ki.
#     But B_row_i[j] itself also needs to be scaled by alpha at the end.
#     Actually we should NOT apply alpha at the end separately if we
#     want fewer passes. Let's just do:
#       First, scale row 0 of B by alpha (since it will be used in
#       computing row 0's result? No, row 0's result is: alpha * (B[0] + sum...))
#     Let's just do:
#       Step 1: Scale rows of B one at a time as we process them.
#       For i in 0..m-1:
#           Scale B[i,:] by alpha  (this happens before starting to touch row i's accumulation)
#           For k in (i+1)..(m-1):
#               a_ki = alpha * A[k, i]
#               For j in 0..n-1: B[i,j] += a_ki * B[k, j]
#
#       But this is wrong: B[k,j] should NOT be scaled by alpha if we're
#       scaling rows in order 0..m-1. Because at step i=0, we scale row 0 by
#       alpha, then for k=1..m-1 add alpha*A[k,0]*B[k,j] where B[k,j] is un-scaled so far.
#       But we need alpha * B[k,j], not B[k,j]. So the a_ki = alpha * A[k,i]
#       trick works! Yes:
#         after scaling row 0 by alpha and adding alpha*A[k,0]*B[k,j] to it,
#         row 0's value = alpha*B[0,j] + sum_{k>=1} alpha*A[k,0]*B[k,j] = alpha*(...)
#         This is the correct result for row 0.
#       For row 1, similarly, we scale row 1 by alpha, then for k=2..m-1
#         add alpha*A[k,1]*B[k,j]. Row 1's value = alpha*B[1,j] + sum_{k>=2} alpha*A[k,1]*B[k,j]
#         But row 1 was already used to update row 0 BEFORE row 1 itself is scaled.
#         So when row 1 is used in row 0's update, B[1,j] is still unscaled. Good!
#       And when row 1 is later used to update row 0? No, row 0 has already been updated.
#       So we only use B[1,j] unscaled, and later row 1 gets scaled by alpha and
#       includes only alpha*A[k,1]*B[k,j] for k>1.
#       So the algorithm uses B rows in their unscaled state when accumulating
#       contributions to earlier rows, and each row is finally scaled by alpha
#       and accumulated as we go. Precisely:
#         for i in 0..m-1:
#            scale B[i,:] by alpha
#            for k in (i+1)..m-1:
#                a_ki = alpha * A[k,i]
#                for all j: B[i,j] += a_ki * B[k,j]   (B[k,j] is unscaled here!)
#
#       This matches: B[i,j] = alpha*B[i,j] + sum_{k>i} alpha*A[k,i]*B[k,j] (unscaled)
#       = alpha * (B[i,j] + sum_{k>i} A[k,i]*B[k,j]) = alpha*(A^T B)[i,j]. Correct!
#
# So we go: for each i from 0 to m-1, scale row i by alpha, then for k = i+1..m-1
# accumulate alpha*A[k,i] * B[k,:] into row i.
#
# Vectorization:
#  - Scale row i by alpha: AVX2 vmulpd with broadcast alpha.
#  - Inner accumulation loop over columns (vec 4 doubles at a time with AVX2 vmulpd + vaddpd).
#  - Inner k-loop over rows i+1..m-1.
#
# If n is small (say < 4), use scalar tail.  We'll do standard
# vector-until-remainder + scalar-tail approach.

        .text
        .globl trmm
        .type trmm, @function
trmm:
        # Parameters (System V AMD64):
        #   rdi = m
        #   rsi = n
        #   xmm0 = alpha
        #   rdx = A
        #   rcx = B
        mov     %rdx, %r10              # r10 = A
        mov     %rcx, %r11              # r11 = B
        # Outer loop: i = 0 .. m-1
        xor     %r8, %r8                # r8 = i

.Li_loop:
        cmp     %rdi, %r8
        jge     .Ldone

        # Compute row_i pointer = B + i * n * 8
        mov     %r8, %rax
        imul    %rsi, %rax              # i * n
        lea     (%r11, %rax, 8), %r9    # r9 = &B[i][0]

        # ---- Scale row i by alpha ----
        # Process j = 0..n-1
        mov     %rsi, %r12              # r12 = remaining elements
        mov     %r9, %r13               # r13 = ptr to row i

        # Vector pass: 4 doubles at a time
        vmovddup %xmm0, %xmm1           # xmm1 = [alpha, alpha]
        vinsertf128 $1, %xmm1, %ymm1, %ymm1   # ymm1 = [alpha]*4

        mov     %r12, %rdx
        shr     $2, %rdx                # rdx = n / 4
        test    %rdx, %rdx
        jz      .Lscale_scalar

.Lscale_vec:
        vmovupd (%r13), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r13)
        add     $32, %r13
        dec     %rdx
        jnz     .Lscale_vec

        and     $3, %r12                # r12 = n % 4 (remaining)
.Lscale_scalar:
        test    %r12, %r12
        jz      .Lscale_done
.Lscale_scalar_loop:
        vmovsd  (%r13), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13)
        add     $8, %r13
        dec     %r12
        jnz     .Lscale_scalar_loop
.Lscale_done:

        # ---- Accumulate: for k = i+1 .. m-1 ----
        # r8 = i
        lea     1(%r8), %r12            # r12 = k
.Lk_loop:
        cmp     %rdi, %r12
        jge     .Lk_done

        # Compute a_ki = alpha * A[k, i] = A[k*m + i]
        mov     %r12, %rax
        imul    %rdi, %rax              # k * m
        add     %r8, %rax               # k*m + i
        vmovsd  (%r10, %rax, 8), %xmm2  # xmm2 = A[k,i]
        vmulsd  %xmm0, %xmm2, %xmm2     # xmm2 = alpha * A[k,i]
        vbroadcastsd %xmm2, %ymm2       # ymm2 = [a_ki] * 4

        # Compute row_k pointer = B + k * n * 8
        mov     %r12, %rax
        imul    %rsi, %rax              # k * n
        lea     (%r11, %rax, 8), %r13   # r13 = &B[k][0]

        # Inner column loop: B[i,j] += a_ki * B[k,j]
        mov     %rsi, %rdx              # rdx = n
        mov     %r9, %rax               # rax = ptr to row i (not modified across k)
        # rax is reset per k? Actually row i ptr is same across all k; we can keep it.
        # But we need to reset each iteration since we use it as running pointer.
        # Use rax as running ptr and reset at each k iteration.

        mov     %rdx, %rcx
        shr     $2, %rcx                # rcx = n / 4
        test    %rcx, %rcx
        jz      .Lacc_scalar

.Lacc_vec:
        vmovupd (%rax), %ymm3
        vmovupd (%r13), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%rax)
        add     $32, %rax
        add     $32, %r13
        dec     %rcx
        jnz     .Lacc_vec

        and     $3, %rdx
.Lacc_scalar:
        test    %rdx, %rdx
        jz      .Lacc_done
.Lacc_scalar_loop:
        vmovsd  (%rax), %xmm3
        vmovsd  (%r13), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%rax)
        add     $8, %rax
        add     $8, %r13
        dec     %rdx
        jnz     .Lacc_scalar_loop
.Lacc_done:

        inc     %r12
        jmp     .Lk_loop

.Lk_done:
        inc     %r8
        jmp     .Li_loop

.Ldone:
        vzeroupper
        ret
        .size trmm, .-trmm
